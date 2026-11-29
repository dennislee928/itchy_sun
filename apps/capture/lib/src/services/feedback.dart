import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Eyes-free feedback: speech + haptics.
abstract interface class FeedbackService {
  Future<void> say(String text);
  Future<void> tick();
  Future<void> error();
}

class DeviceFeedbackService implements FeedbackService {
  DeviceFeedbackService({this.language = 'zh-TW'});
  final String language;
  final _tts = FlutterTts();
  bool _configured = false;

  @override
  Future<void> say(String text) async {
    if (!_configured) {
      await _tts.setLanguage(language);
      await _tts.setSpeechRate(0.55);
      await _tts.awaitSpeakCompletion(true);
      _configured = true;
    }
    await _tts.speak(text);
  }

  @override
  Future<void> tick() => HapticFeedback.mediumImpact();

  @override
  Future<void> error() => HapticFeedback.heavyImpact();
}

class RecordingFeedback implements FeedbackService {
  final said = <String>[];
  int ticks = 0;
  int errors = 0;

  @override
  Future<void> say(String text) async => said.add(text);
  @override
  Future<void> tick() async => ticks++;
  @override
  Future<void> error() async => errors++;
}
