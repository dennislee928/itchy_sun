import 'dart:async';

import 'package:speech_to_text/speech_to_text.dart';

/// One-shot dictation. Implementations must prefer on-device recognition.
abstract interface class SpeechService {
  Future<bool> init();

  /// Listens until a pause of [pauseFor] (or [maxFor]) and returns the final
  /// transcript, or null if nothing was recognised / permission was denied.
  Future<String?> listenOnce({
    required String localeId,
    Duration pauseFor = const Duration(seconds: 2),
    Duration maxFor = const Duration(seconds: 30),
    void Function(String partial)? onPartial,
    List<String> phrases = const [],
  });

  Future<void> stop();
}

class DeviceSpeechService implements SpeechService {
  DeviceSpeechService({this.requireOnDevice = true});

  /// When on-device recognition is unavailable for the locale, the plugin
  /// fails; [requireOnDevice] false falls back to network recognition.
  final bool requireOnDevice;
  final _stt = SpeechToText();
  bool _ready = false;

  @override
  Future<bool> init() async => _ready = await _stt.initialize();

  @override
  Future<String?> listenOnce({
    required String localeId,
    Duration pauseFor = const Duration(seconds: 2),
    Duration maxFor = const Duration(seconds: 30),
    void Function(String partial)? onPartial,
    List<String> phrases = const [],
  }) async {
    if (!_ready && !await init()) return null;
    final done = Completer<String?>();
    var last = '';
    void finish() {
      if (!done.isCompleted) {
        done.complete(last.trim().isEmpty ? null : last.trim());
      }
    }

    _stt.statusListener = (s) {
      if (s == SpeechToText.doneStatus ||
          s == SpeechToText.notListeningStatus) {
        // Give the final result callback a moment to land.
        Future<void>.delayed(const Duration(milliseconds: 300), finish);
      }
    };
    _stt.errorListener = (_) => finish();
    await _stt.listen(
      onResult: (r) {
        last = r.recognizedWords;
        onPartial?.call(last);
        if (r.finalResult) finish();
      },
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        onDevice: requireOnDevice,
        partialResults: true,
        listenMode: ListenMode.dictation,
        pauseFor: pauseFor,
        listenFor: maxFor,
        contextualPhrases: phrases.isEmpty ? null : phrases,
        cancelOnError: true,
      ),
    );
    return done.future.timeout(
      maxFor + const Duration(seconds: 3),
      onTimeout: () {
        return last.trim().isEmpty ? null : last.trim();
      },
    );
  }

  @override
  Future<void> stop() => _stt.stop();
}

/// Scripted speech for tests and the simulator.
class FakeSpeechService implements SpeechService {
  FakeSpeechService(this.script);
  final List<String?> script;
  int calls = 0;

  @override
  Future<bool> init() async => true;

  @override
  Future<String?> listenOnce({
    required String localeId,
    Duration pauseFor = const Duration(seconds: 2),
    Duration maxFor = const Duration(seconds: 30),
    void Function(String partial)? onPartial,
    List<String> phrases = const [],
  }) async {
    final s = calls < script.length ? script[calls] : null;
    calls++;
    if (s != null) onPartial?.call(s);
    return s;
  }

  @override
  Future<void> stop() async {}
}
