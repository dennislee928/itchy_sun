import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'data/crowd_repository.dart';
import 'domain/commute.dart';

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
