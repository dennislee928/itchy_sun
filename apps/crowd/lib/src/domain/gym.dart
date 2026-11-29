import 'dart:math' as math;

import 'venues.dart';

class LatLng {
  const LatLng(this.lat, this.lng);
  final double lat;
  final double lng;
}

/// Great-circle distance in metres.
double distanceM(LatLng a, LatLng b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

final _public = RegExp(
  r'運動中心|國民運動|市立|區立|縣立|公立|體育館|體育場|活動中心|青少年|sports center',
  caseSensitive: false,
);

/// A gym from Google Places (New) Nearby Search.
class Gym {
  const Gym({
    required this.id,
    required this.name,
    required this.location,
    this.address,
    this.rating,
    this.ratingCount = 0,
    this.openNow,
    this.primaryType,
    this.mapsUri,
  });

  final String id;
  final String name;
  final LatLng location;
  final String? address;
  final double? rating;
  final int ratingCount;
  final bool? openNow;
  final String? primaryType;
  final String? mapsUri;

  /// Heuristic: municipal sports centres and similar are public.
  bool get isPublic =>
      _public.hasMatch(name) || primaryType == 'sports_complex';

  /// Id used for crowd reports on the edge proxy.
  String get reportId => 'place:$id';

  /// Taipei sports centre with live counts, if this is one of them.
  Venue? get liveVenue {
    if (!name.contains('運動中心')) return null;
    for (final v in venues) {
      final district = v.name.replaceAll('運動中心', '');
      if (name.contains(district)) return v;
    }
    return null;
  }

  static Gym? fromPlace(Map<String, Object?> p) {
    final id = p['id'] as String?;
    final loc = p['location'] as Map<String, Object?>?;
    final name =
        (p['displayName'] as Map<String, Object?>?)?['text'] as String?;
    if (id == null || loc == null || name == null) return null;
    return Gym(
      id: id,
      name: name,
      location: LatLng(
        (loc['latitude']! as num).toDouble(),
        (loc['longitude']! as num).toDouble(),
      ),
      address: p['formattedAddress'] as String?,
      rating: (p['rating'] as num?)?.toDouble(),
      ratingCount: (p['userRatingCount'] as num?)?.toInt() ?? 0,
      openNow:
          (p['currentOpeningHours'] as Map<String, Object?>?)?['openNow']
              as bool?,
      primaryType: p['primaryType'] as String?,
      mapsUri: p['googleMapsUri'] as String?,
    );
  }
}

/// Places (New) searchNearby response → gyms (missing fields skipped).
List<Gym> parsePlaces(Map<String, Object?> json) => [
  for (final p
      in ((json['places'] as List?) ?? const []).cast<Map<String, Object?>>())
    ?Gym.fromPlace(p),
];

enum EstimateSource { live, reports, model, closed }

class CrowdEstimate {
  const CrowdEstimate({
    required this.people,
    required this.capacity,
    required this.source,
    this.reportCount = 0,
  });
  final int people;
  final int capacity;
  final EstimateSource source;
  final int reportCount;

  double get ratio => capacity == 0 ? 0 : people / capacity;

  String get level => switch (ratio) {
    < 0.35 => '空',
    < 0.7 => '普通',
    _ => '擁擠',
  };
}

/// Rough floor capacity. Public sports centres publish ~80–150 for the gym
/// floor; private gyms scale loosely with how many people review them.
int estimateCapacity(Gym g) {
  if (g.isPublic) return 120;
  final c = 25 + 5 * math.sqrt(g.ratingCount.toDouble());
  return c.clamp(20, 250).round();
}

// Typical gym occupancy share by local hour, from operator-published
// patterns (morning bump, evening peak 18–21, quiet after 22).
const _weekday = <double>[
  .02, .01, .01, .01, .02, .08, .22, .30, .25, .18, .16, .18, //
  .24, .22, .18, .20, .30, .50, .78, .90, .82, .60, .35, .12,
];
const _weekend = <double>[
  .03, .02, .01, .01, .01, .04, .10, .20, .32, .45, .55, .58, //
  .52, .48, .50, .55, .58, .55, .48, .40, .32, .22, .12, .06,
];

/// Share of capacity typically present at [at] (local time of the device).
double typicalShare(DateTime at) {
  final weekend =
      at.weekday == DateTime.saturday || at.weekday == DateTime.sunday;
  return (weekend ? _weekend : _weekday)[at.hour];
}

/// Best available crowd number: live count > fresh reports > hour model.
CrowdEstimate estimateCrowd(
  Gym g,
  DateTime now, {
  ({int count, int capacity})? live,
  ({double ratio, int n})? reports,
}) {
  if (live != null) {
    return CrowdEstimate(
      people: live.count,
      capacity: live.capacity,
      source: EstimateSource.live,
    );
  }
  final cap = estimateCapacity(g);
  if (reports != null && reports.n > 0) {
    return CrowdEstimate(
      people: (reports.ratio * cap).round(),
      capacity: cap,
      source: EstimateSource.reports,
      reportCount: reports.n,
    );
  }
  if (g.openNow == false) {
    return CrowdEstimate(
      people: 0,
      capacity: cap,
      source: EstimateSource.closed,
    );
  }
  return CrowdEstimate(
    people: (typicalShare(now) * cap).round(),
    capacity: cap,
    source: EstimateSource.model,
  );
}
