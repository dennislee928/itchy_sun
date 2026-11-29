import 'dart:async';

import 'messages.g.dart';

/// What an OS-level trigger asked the app to do.
enum CaptureTrigger {
  /// Start a voice capture (Action Button, Shortcut, QS tile, shortcut).
  capture,

  /// Count one workout set without speech.
  count,

  /// Open the screenless bedtime brain-dump.
  night;

  static CaptureTrigger? parse(String? s) =>
      values.where((v) => v.name == s).firstOrNull;
}

/// Source of OS triggers. Apps depend on this interface; tests use
/// [FakeTriggerSource].
abstract interface class TriggerSource {
  /// Triggers arriving while the app runs, plus the one that launched it.
  Stream<CaptureTrigger> get triggers;
  Future<PlatformCaps> capabilities(String speechLocale);
  void dispose();
}

class PlatformTriggerSource implements TriggerSource, TriggerFlutterApi {
  PlatformTriggerSource({TriggerHostApi? host})
    : _host = host ?? TriggerHostApi() {
    TriggerFlutterApi.setUp(this);
  }

  final TriggerHostApi _host;
  final _controller = StreamController<CaptureTrigger>.broadcast();

  @override
  Stream<CaptureTrigger> get triggers async* {
    // Cold start: the trigger that launched the app.
    final pending = CaptureTrigger.parse(await _host.consumePendingTrigger());
    if (pending != null) yield pending;
    yield* _controller.stream;
  }

  /// Call on app resume: the trigger may have been stored while paused.
  Future<void> checkPending() async {
    final t = CaptureTrigger.parse(await _host.consumePendingTrigger());
    if (t != null) _controller.add(t);
  }

  @override
  void onTrigger(String trigger) {
    final t = CaptureTrigger.parse(trigger);
    if (t != null) _controller.add(t);
  }

  @override
  Future<PlatformCaps> capabilities(String speechLocale) =>
      _host.capabilities(speechLocale);

  @override
  void dispose() {
    TriggerFlutterApi.setUp(null);
    _controller.close();
  }
}

class FakeTriggerSource implements TriggerSource {
  FakeTriggerSource({PlatformCaps? caps})
    : caps =
          caps ??
          PlatformCaps(
            platform: 'fake',
            osVersion: '0',
            appIntents: false,
            quickSettingsTile: false,
            onDeviceSpeech: true,
          );

  final PlatformCaps caps;
  final _controller = StreamController<CaptureTrigger>.broadcast();

  void fire(CaptureTrigger t) => _controller.add(t);

  @override
  Stream<CaptureTrigger> get triggers => _controller.stream;
  @override
  Future<PlatformCaps> capabilities(String speechLocale) async => caps;
  @override
  void dispose() => _controller.close();
}
