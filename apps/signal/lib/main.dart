import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'src/app.dart';
import 'src/data/sources.dart';
import 'src/providers.dart';

/// Tokens live in Keychain / Android Keystore-backed storage, never in SQLite.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore([this._s = const FlutterSecureStorage()]);
  final FlutterSecureStorage _s;

  @override
  Future<String?> read(String sourceId) => _s.read(key: 'token:$sourceId');

  @override
  Future<void> write(String sourceId, String? token) => token == null
      ? _s.delete(key: 'token:$sourceId')
      : _s.write(key: 'token:$sourceId', value: token);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final scheduler = LocalScheduler(
    channelId: 'signal_review',
    channelName: '複習提醒',
  );
  await scheduler.init();
  runApp(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(openDocumentStore('signal')),
        schedulerProvider.overrideWithValue(scheduler),
        tokenStoreProvider.overrideWithValue(const SecureTokenStore()),
      ],
      child: const SignalApp(),
    ),
  );
}
