import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut:
        'android/src/main/kotlin/dev/itchysun/native_bridge/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'dev.itchysun.native_bridge'),
    swiftOut: 'ios/native_bridge/Sources/native_bridge/Messages.g.swift',
    dartPackageName: 'native_bridge',
  ),
)
/// What the OS lets this app do for screenless capture on this device.
class PlatformCaps {
  PlatformCaps({
    required this.platform,
    required this.osVersion,
    required this.appIntents,
    required this.quickSettingsTile,
    required this.onDeviceSpeech,
  });

  String platform;
  String osVersion;

  /// iOS 16+: App Intents / Shortcuts / Action Button can launch a capture.
  bool appIntents;

  /// Android 7+: a Quick Settings tile can launch a capture.
  bool quickSettingsTile;

  /// On-device recognition available for the requested locale.
  bool onDeviceSpeech;
}

@HostApi()
abstract class TriggerHostApi {
  /// The trigger ("capture" | "count" | "night") that launched or resumed the
  /// app, consumed once. Null when the app was opened normally.
  String? consumePendingTrigger();

  PlatformCaps capabilities(String speechLocale);
}

@FlutterApi()
abstract class TriggerFlutterApi {
  /// Fired when a trigger arrives while the Flutter engine is running.
  void onTrigger(String trigger);
}

class BatteryInfo {
  BatteryInfo({required this.level, required this.charging});

  /// 0–100, or -1 when unknown (e.g. Simulator).
  int level;
  bool charging;
}

@HostApi()
abstract class DeviceHostApi {
  BatteryInfo battery();
}
