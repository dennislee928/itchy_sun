# native_bridge

A Pigeon-based plugin that delivers **screenless triggers** to Dart and probes what the platform supports.

| Platform | Trigger sources | Mechanism |
|---|---|---|
| iOS 16+ | Action Button, Shortcuts, Siri, Spotlight | The host app's App Intents (in `Runner/AppDelegate.swift`) write `dev.itchysun.pendingTrigger` to UserDefaults and post `dev.itchysun.trigger` |
| Android 7+ | Quick Settings tile (`CaptureTileService`), launcher shortcuts | Launch intent extra `dev.itchysun.trigger` |

`capabilities(locale)` reports whether on-device speech recognition is available. It uses `SFSpeechRecognizer.supportsOnDeviceRecognition` on iOS and `SpeechRecognizer.isOnDeviceRecognitionAvailable` on Android (API 31+).

Regenerate the bindings with `dart run pigeon --input pigeons/messages.dart`.
