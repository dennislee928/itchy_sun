import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:native_bridge/native_bridge.dart';

import 'src/app.dart';
import 'src/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final scheduler = LocalScheduler(channelName: '快記提醒');
  await scheduler.init();
  runApp(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(openDocumentStore('capture')),
        schedulerProvider.overrideWithValue(scheduler),
        triggerSourceProvider.overrideWithValue(PlatformTriggerSource()),
      ],
      child: const CaptureApp(),
    ),
  );
}
