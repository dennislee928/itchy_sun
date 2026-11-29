import 'dart:async';

import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:native_bridge/native_bridge.dart';

import 'domain/capture_entry.dart';
import 'providers.dart';
import 'ui/capture_page.dart';
import 'ui/home_page.dart';
import 'ui/review_page.dart';
import 'ui/workout_page.dart';

GoRouter buildRouter() => GoRouter(
  routes: [
    GoRoute(path: '/', builder: (_, _) => const HomePage()),
    GoRoute(
      path: '/capture/:mode',
      builder: (_, s) => CapturePage(
        mode: CaptureMode.values.byName(s.pathParameters['mode']!),
        autoStart: s.uri.queryParameters['auto'] == '1',
      ),
    ),
    GoRoute(
      path: '/workout',
      builder: (_, s) =>
          WorkoutPage(tapOnOpen: s.uri.queryParameters['tap'] == '1'),
    ),
    GoRoute(path: '/review', builder: (_, _) => const ReviewPage()),
  ],
);

/// Route for an OS trigger.
String routeForTrigger(CaptureTrigger t) => switch (t) {
  CaptureTrigger.capture => '/capture/ride?auto=1',
  CaptureTrigger.count => '/workout?tap=1',
  CaptureTrigger.night => '/capture/night',
};

class CaptureApp extends ConsumerStatefulWidget {
  const CaptureApp({super.key, this.router});
  final GoRouter? router;

  @override
  ConsumerState<CaptureApp> createState() => _CaptureAppState();
}

class _CaptureAppState extends ConsumerState<CaptureApp>
    with WidgetsBindingObserver {
  late final GoRouter _router = widget.router ?? buildRouter();
  StreamSubscription<CaptureTrigger>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final src = ref.read(triggerSourceProvider);
    _sub = src.triggers.listen((t) => _router.go(routeForTrigger(t)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final src = ref.read(triggerSourceProvider);
    if (state == AppLifecycleState.resumed && src is PlatformTriggerSource) {
      src.checkPending();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: '無螢幕快記',
    theme: buildTheme(AppSeeds.capture, Brightness.light),
    darkTheme: buildTheme(AppSeeds.capture, Brightness.dark),
    routerConfig: _router,
  );
}
