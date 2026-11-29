import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import 'data/crowd_repository.dart';
import 'data/places_client.dart';
import 'domain/commute.dart';
import 'domain/gym.dart';

final storeProvider = Provider<DocumentStore>(
  (ref) => throw UnimplementedError(),
);
final httpProvider = Provider<http.Client>((ref) => http.Client());
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final repoProvider = Provider<CrowdRepository>(
  (ref) => CrowdRepository(
    store: ref.watch(storeProvider),
    client: ref.watch(httpProvider),
    clock: ref.watch(clockProvider),
  ),
);

final proxyProvider = FutureProvider<String?>(
  (ref) => ref.watch(repoProvider).proxyUrl(),
);
final snapshotsProvider = FutureProvider<List<VenueSnapshot>>((ref) {
  ref.watch(proxyProvider);
  return ref.watch(repoProvider).snapshots();
});
final tripsProvider = StreamProvider<List<Trip>>(
  (ref) => ref.watch(repoProvider).watchTrips(),
);

final tripStatusProvider = FutureProvider<List<TripStatus>>((ref) async {
  final trips = ref.watch(tripsProvider).value ?? const <Trip>[];
  final snaps = await ref.watch(snapshotsProvider.future);
  final repo = ref.watch(repoProvider);
  return Future.wait([
    for (final t in trips)
      repo.status(t, snaps.where((s) => s.venue.id == t.venueId).firstOrNull),
  ]);
});

class LocationException implements Exception {
  LocationException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Current position from the phone's location services (GPS / Wi-Fi).
final locationProvider = FutureProvider<LatLng>((ref) async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw LocationException('定位服務未開啟');
  }
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
    throw LocationException('未允許定位：請到設定開啟位置權限');
  }
  final pos = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.medium,
      timeLimit: Duration(seconds: 15),
    ),
  );
  return LatLng(pos.latitude, pos.longitude);
});

class RadiusKm extends AsyncNotifier<double> {
  @override
  Future<double> build() => ref.watch(repoProvider).radiusKm();

  Future<void> set(double km) async {
    state = AsyncData(km);
    await ref.read(repoProvider).setRadiusKm(km);
  }
}

final radiusProvider = AsyncNotifierProvider<RadiusKm, double>(RadiusKm.new);

final placesKeyProvider = FutureProvider<String?>(
  (ref) => ref.watch(repoProvider).placesKey(),
);

class NearbyGym {
  const NearbyGym(this.gym, this.distanceM, this.estimate);
  final Gym gym;
  final double distanceM;
  final CrowdEstimate estimate;
}

class PlacesKeyMissing implements Exception {
  @override
  String toString() => '尚未設定 Google Places API key';
}

final nearbyProvider = FutureProvider<List<NearbyGym>>((ref) async {
  final key = await ref.watch(placesKeyProvider.future);
  if (key == null) throw PlacesKeyMissing();
  final km = await ref.watch(radiusProvider.future);
  final at = await ref.watch(locationProvider.future);
  final repo = ref.watch(repoProvider);
  final gyms = await PlacesClient(
    ref.watch(httpProvider),
    key,
  ).nearbyGyms(at, km * 1000);
  final now = ref.watch(clockProvider)();
  final needLive = gyms.any((g) => g.liveVenue != null);
  final results = await Future.wait([
    if (needLive)
      ref.watch(snapshotsProvider.future)
    else
      Future.value(const <VenueSnapshot>[]),
    repo.reportsFor(gyms.map((g) => g.reportId)),
  ]);
  final snaps = results[0] as List<VenueSnapshot>;
  final reports = results[1] as Map<String, ({double ratio, int n})>;
  return [
    for (final g in gyms)
      NearbyGym(
        g,
        distanceM(at, g.location),
        estimateCrowd(
          g,
          now,
          live: _liveGym(snaps, g),
          reports: reports[g.reportId],
        ),
      ),
  ];
});

({int count, int capacity})? _liveGym(List<VenueSnapshot> snaps, Gym g) {
  final v = g.liveVenue;
  if (v == null) return null;
  final s = snaps.where((s) => s.venue.id == v.id).firstOrNull;
  final a = s?.area('健身房') ?? s?.areas.firstOrNull;
  return a == null ? null : (count: a.count, capacity: a.capacity);
}
