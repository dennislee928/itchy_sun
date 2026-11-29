# Spike B1: screenless trigger and on-device speech

**Status:** implemented with the fallback design. Compile and unit/widget tests are verified here; **device checks are still needed** (see the checklist).

## Question
Can a capture start without looking at or unlocking the screen, and can the transcript stay on the device?

## Evidence before building
- iOS `AudioRecordingIntent`: developer-forum reports say third-party apps can't *start* mic capture from the background, Action Button or lock screen unless a session began in the foreground. Treated as **no-go** for "zero-UI" recording.
- iOS 26 `SpeechAnalyzer` is on-device but doesn't run in the Simulator. We use `speech_to_text` (SFSpeechRecognizer / Android SpeechRecognizer) with `onDevice: true`, and `native_bridge.capabilities()` reports per-locale on-device support at runtime.

## Design chosen (fallback from the plan)
| Platform | Trigger | Path |
|---|---|---|
| iOS 16+ | Action Button → Shortcut "Quick capture" / Siri / Spotlight | `StartCaptureIntent` (`openAppWhenRun`) → UserDefaults + NotificationCenter → `native_bridge` → Flutter routes to `/capture/ride?auto=1` and listens immediately on a black screen |
| Android 7+ | Quick Settings tile (`CaptureTileService`, usable from the lock screen) and launcher shortcuts | launch intent extra `dev.itchysun.trigger` → `native_bridge` → same route |
| Both | Bluetooth shutter remote / headset button (Volume Up, Enter, Play/Pause) | `RemoteKeyListener` while the capture/workout page is foreground |

## Verified in this repo
- `flutter build ios --debug --no-codesign` succeeds. `Runner.app/Metadata.appintents` contains `StartCaptureIntent`, `CountSetIntent` and `NightDumpIntent`.
- 3 native_bridge tests (cold-start + live trigger delivery) and 19 capture tests (flow, workout counter, trigger → route, Volume Up → +1 set).
- The Android build runs in CI (`build-android`); there's no local Android SDK on the dev Mac.

## Device checklist (needs device)
- [ ] iPhone with Action Button: assign the "Quick capture" shortcut; from the lock screen, check whether the app opens and starts listening, or whether Face ID is needed first.
- [ ] `capabilities('zh-TW').onDeviceSpeech` on iOS 26 and Android 14+: if false, decide whether to allow network STT (`DeviceSpeechService(requireOnDevice: false)`).
- [ ] The QS tile from the lock screen on Android 14+ (`startActivityAndCollapse(PendingIntent)`).
- [ ] BT shutter remote: which key it sends, and whether Android volume keys reach Flutter or are consumed by the system.
- [ ] Ride mode: wind noise with a 3 s `pauseFor`.

## Effect on the score
B's C3 feasibility is **5 → 4** until the device checklist passes. The "zero-UI" recording claim is replaced by "one press opens a black listening screen".
