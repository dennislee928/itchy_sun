import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:native_bridge/native_bridge.dart';

import 'src/app.dart';
import 'src/data/health_gateway.dart';
import 'src/data/repositories.dart';
import 'src/providers.dart';

class SecureSecretStore implements SecretStore {
  const SecureSecretStore([this._s = const FlutterSecureStorage()]);
  final FlutterSecureStorage _s;
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String? value) =>
      value == null ? _s.delete(key: key) : _s.write(key: key, value: value);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final scheduler = LocalScheduler(
    channelId: 'sleep_bedtime',
    channelName: '睡前提醒',
  );
  await scheduler.init();
  runApp(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(openDocumentStore('sleep')),
        healthProvider.overrideWithValue(DeviceHealthGateway()),
        batteryProvider.overrideWithValue(PlatformBatterySource()),
        secretsProvider.overrideWithValue(const SecureSecretStore()),
        schedulerProvider.overrideWithValue(scheduler),
      ],
      child: const SleepApp(),
    ),
  );
}
