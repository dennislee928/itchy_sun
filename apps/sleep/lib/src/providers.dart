import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:native_bridge/native_bridge.dart';

import 'data/health_gateway.dart';
import 'data/repositories.dart';
import 'domain/devices.dart';
import 'domain/sleep.dart';

final storeProvider = Provider<DocumentStore>(
  (ref) => throw UnimplementedError(),
);
final healthProvider = Provider<HealthGateway>((ref) => FakeHealthGateway());
final batteryProvider = Provider<BatterySource>((ref) => FakeBatterySource());
final secretsProvider = Provider<SecretStore>((ref) => MemorySecretStore());
final schedulerProvider = Provider<NoteScheduler>((ref) => MemoryScheduler());
final httpProvider = Provider<http.Client>((ref) => http.Client());
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final sleepRepoProvider = Provider<SleepRepository>(
  (ref) => SleepRepository(
    store: ref.watch(storeProvider),
    health: ref.watch(healthProvider),
    clock: ref.watch(clockProvider),
  ),
);

final statusRepoProvider = Provider<StatusRepository>(
  (ref) => StatusRepository(
    store: ref.watch(storeProvider),
    client: ref.watch(httpProvider),
    secrets: ref.watch(secretsProvider),
    battery: ref.watch(batteryProvider),
    scheduler: ref.watch(schedulerProvider),
    clock: ref.watch(clockProvider),
  ),
);

final nightsProvider = FutureProvider<List<NightSummary>>(
  (ref) => ref.watch(sleepRepoProvider).nights(),
);
final settingsProvider = FutureProvider<StatusSettings>(
  (ref) => ref.watch(statusRepoProvider).settings(),
);
final devicesProvider =
    FutureProvider<({List<DeviceBattery> devices, String? error})>((ref) {
      ref.watch(settingsProvider);
      return ref.watch(statusRepoProvider).devices();
    });
