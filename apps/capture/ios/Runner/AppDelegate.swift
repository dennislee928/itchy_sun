import AppIntents
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}

// MARK: - Screenless triggers (Action Button, Shortcuts, Siri, Spotlight)
//
// Spike finding (docs/spikes/B1-screenless-trigger.md): third-party apps
// cannot reliably *start* mic capture from the background, so these intents
// open the app (`openAppWhenRun`) and hand the trigger to Flutter via the
// native_bridge plugin, which starts listening on a black screen.

/// Must match native_bridge's TriggerKeys.
private enum CaptureTriggerHandoff {
  static func send(_ trigger: String) {
    UserDefaults.standard.set(trigger, forKey: "dev.itchysun.pendingTrigger")
    NotificationCenter.default.post(name: Notification.Name("dev.itchysun.trigger"), object: trigger)
  }
}

@available(iOS 16.0, *)
struct StartCaptureIntent: AppIntent {
  static var title: LocalizedStringResource = "Quick capture"
  static var description = IntentDescription("Start a voice capture on a black screen.")
  static var openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    CaptureTriggerHandoff.send("capture")
    return .result()
  }
}

@available(iOS 16.0, *)
struct CountSetIntent: AppIntent {
  static var title: LocalizedStringResource = "Count workout set"
  static var description = IntentDescription("Log one workout set.")
  static var openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    CaptureTriggerHandoff.send("count")
    return .result()
  }
}

@available(iOS 16.0, *)
struct NightDumpIntent: AppIntent {
  static var title: LocalizedStringResource = "Bedtime brain-dump"
  static var description = IntentDescription("Open the screenless bedtime capture.")
  static var openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    CaptureTriggerHandoff.send("night")
    return .result()
  }
}

@available(iOS 16.0, *)
struct CaptureShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: StartCaptureIntent(),
      phrases: ["Quick capture with \(.applicationName)", "\(.applicationName) capture"],
      shortTitle: "Quick capture",
      systemImageName: "mic.fill"
    )
    AppShortcut(
      intent: CountSetIntent(),
      phrases: ["Count a set with \(.applicationName)"],
      shortTitle: "Count set",
      systemImageName: "figure.strengthtraining.traditional"
    )
    AppShortcut(
      intent: NightDumpIntent(),
      phrases: ["Brain dump with \(.applicationName)"],
      shortTitle: "Brain dump",
      systemImageName: "moon.fill"
    )
  }
}
