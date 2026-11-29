import Flutter
import Speech
import UIKit

/// Keys shared with the host app's App Intents (see apps/*/ios/Runner).
/// The intent stores the trigger in UserDefaults (covers cold start) and
/// posts a notification (covers a running engine).
enum TriggerKeys {
  static let defaultsKey = "dev.itchysun.pendingTrigger"
  static let notification = Notification.Name("dev.itchysun.trigger")
  static let known: Set<String> = ["capture", "count", "night"]
}

public class NativeBridgePlugin: NSObject, FlutterPlugin, TriggerHostApi, DeviceHostApi {
  private var flutterApi: TriggerFlutterApi?
  private var observer: NSObjectProtocol?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = NativeBridgePlugin()
    TriggerHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
    DeviceHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
    instance.flutterApi = TriggerFlutterApi(binaryMessenger: registrar.messenger())
    instance.observer = NotificationCenter.default.addObserver(
      forName: TriggerKeys.notification, object: nil, queue: .main
    ) { [weak instance] note in
      guard let trigger = note.object as? String else { return }
      instance?.deliver(trigger)
    }
  }

  deinit {
    if let observer { NotificationCenter.default.removeObserver(observer) }
  }

  private func deliver(_ trigger: String) {
    guard TriggerKeys.known.contains(trigger), let api = flutterApi else { return }
    Task { @MainActor in
      do {
        try await api.onTrigger(trigger: trigger)
        // Delivered live: drop the cold-start copy.
        UserDefaults.standard.removeObject(forKey: TriggerKeys.defaultsKey)
      } catch {
        // Dart listener not ready; consumePendingTrigger() will pick it up.
      }
    }
  }

  func consumePendingTrigger() throws -> String? {
    let d = UserDefaults.standard
    guard let t = d.string(forKey: TriggerKeys.defaultsKey) else { return nil }
    d.removeObject(forKey: TriggerKeys.defaultsKey)
    return TriggerKeys.known.contains(t) ? t : nil
  }

  func capabilities(speechLocale: String) throws -> PlatformCaps {
    let recognizer = SFSpeechRecognizer(locale: Locale(identifier: speechLocale))
    var appIntents = false
    if #available(iOS 16.0, *) { appIntents = true }
    return PlatformCaps(
      platform: "ios",
      osVersion: UIDevice.current.systemVersion,
      appIntents: appIntents,
      quickSettingsTile: false,
      onDeviceSpeech: recognizer?.supportsOnDeviceRecognition ?? false
    )
  }

  func battery() throws -> BatteryInfo {
    let device = UIDevice.current
    device.isBatteryMonitoringEnabled = true
    let level = device.batteryLevel  // -1.0 when unknown (Simulator)
    let charging = device.batteryState == .charging || device.batteryState == .full
    return BatteryInfo(level: level < 0 ? -1 : Int64((level * 100).rounded()), charging: charging)
  }
}
