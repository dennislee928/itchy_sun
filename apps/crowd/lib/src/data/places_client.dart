import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/gym.dart';

class PlacesException implements Exception {
  PlacesException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => 'Google Places $status: $message';
}

/// Google Places API (New) Nearby Search for gyms.
///
/// Nearby Search returns at most 20 places per request, so each type is
/// queried separately and merged (up to 60 distinct places).
class PlacesClient {
  PlacesClient(
    this.client,
    this.apiKey, {
    this.bundleId = 'dev.itchysun.crowd',
  });

  final http.Client client;
  final String apiKey;

  /// Sent so a key restricted to this iOS app is accepted.
  final String bundleId;

  static const endpoint =
      'https://places.googleapis.com/v1/places:searchNearby';
  static const types = ['gym', 'fitness_center', 'sports_complex'];
  static const fieldMask =
      'places.id,places.displayName,places.location,places.formattedAddress,'
      'places.rating,places.userRatingCount,places.currentOpeningHours.openNow,'
      'places.primaryType,places.googleMapsUri';

  /// Max radius Places allows.
  static const maxRadiusM = 50000.0;

  Future<List<Gym>> nearbyGyms(LatLng at, double radiusM) async {
    final r = radiusM.clamp(100.0, maxRadiusM);
    final results = await Future.wait(types.map((t) => _search(at, r, t)));
    final byId = <String, Gym>{};
    for (final g in results.expand((l) => l)) {
      byId.putIfAbsent(g.id, () => g);
    }
    final out =
        byId.values.where((g) => distanceM(at, g.location) <= r).toList()..sort(
          (a, b) =>
              distanceM(at, a.location).compareTo(distanceM(at, b.location)),
        );
    return out;
  }

  Future<List<Gym>> _search(LatLng at, double radiusM, String type) async {
    final res = await client
        .post(
          Uri.parse(endpoint),
          headers: {
            'content-type': 'application/json',
            'x-goog-api-key': apiKey,
            'x-goog-fieldmask': fieldMask,
            'x-ios-bundle-identifier': bundleId,
          },
          body: jsonEncode({
            'includedTypes': [type],
            'maxResultCount': 20,
            'rankPreference': 'DISTANCE',
            'languageCode': 'zh-TW',
            'locationRestriction': {
              'circle': {
                'center': {'latitude': at.lat, 'longitude': at.lng},
                'radius': radiusM,
              },
            },
          }),
        )
        .timeout(const Duration(seconds: 15));
    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode != 200) {
      var msg = body;
      try {
        msg = ((jsonDecode(body) as Map)['error'] as Map)['message'] as String;
      } on Object {
        // keep raw body
      }
      throw PlacesException(res.statusCode, msg);
    }
    return parsePlaces(jsonDecode(body) as Map<String, Object?>);
  }
}
