import '../data/capture_repository.dart';
import '../services/feedback.dart';
import '../services/speech.dart';
import 'capture_entry.dart';
import 'confirmation.dart';

/// listen → route → persist → confirm, with eyes-free feedback at each step.
class CaptureFlow {
  CaptureFlow({
    required this.speech,
    required this.feedback,
    required this.repo,
    this.localeId = 'zh-TW',
  });

  final SpeechService speech;
  final FeedbackService feedback;
  final CaptureRepository repo;
  final String localeId;
  bool _busy = false;

  bool get busy => _busy;

  /// Returns the saved entry, or null when nothing was heard (or busy).
  Future<CaptureEntry?> captureOnce(
    CaptureMode mode, {
    void Function(String partial)? onPartial,
  }) async {
    if (_busy) return null;
    _busy = true;
    try {
      await feedback.tick(); // "listening" cue
      final text = await speech.listenOnce(
        localeId: localeId,
        // Riders talk in bursts; give them longer pauses.
        pauseFor: mode == CaptureMode.ride
            ? const Duration(seconds: 3)
            : const Duration(seconds: 2),
        onPartial: onPartial,
      );
      if (text == null) {
        await feedback.error();
        if (mode != CaptureMode.night) await feedback.say('沒聽到');
        return null;
      }
      final entry = await repo.captureText(text, mode: mode);
      await feedback.say(confirmationFor(entry));
      return entry;
    } finally {
      _busy = false;
    }
  }
}
