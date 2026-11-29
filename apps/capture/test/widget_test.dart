import 'package:capture/src/app.dart';
import 'package:capture/src/providers.dart';
import 'package:capture/src/services/feedback.dart';
import 'package:capture/src/services/speech.dart';
import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:core_ui/core_ui.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_bridge/native_bridge.dart';

void main() {
  late DocumentStore store;
  late FakeTriggerSource triggers;
  late RecordingFeedback fb;

  setUp(() {
    store = DocumentStore(NativeDatabase.memory());
    triggers = FakeTriggerSource();
    fb = RecordingFeedback();
    // wakelock_plus has no test implementation.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async => const StandardMessageCodec().encodeMessage(<Object?>[]),
        );
  });

  Widget app({List<String?> speech = const []}) => ProviderScope(
    overrides: [
      storeProvider.overrideWithValue(store),
      schedulerProvider.overrideWithValue(MemoryScheduler()),
      triggerSourceProvider.overrideWithValue(triggers),
      speechProvider.overrideWithValue(FakeSpeechService(speech)),
      feedbackProvider.overrideWithValue(fb),
    ],
    child: const CaptureApp(),
  );

  testWidgets('home shows the four modes and capabilities', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    for (final t in ['騎車快記', '訓練組數', '睡前卸載', '晨間回顧']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.textContaining('裝置端語音辨識：可用'), findsOneWidget);
  });

  testWidgets('Action Button trigger opens ride capture and auto-listens', (
    tester,
  ) async {
    await tester.pumpWidget(app(speech: ['提醒我明天八點繳費']));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      triggers.fire(CaptureTrigger.capture);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('提醒：明天八點繳費'), findsOneWidget);
    expect(fb.said.single, startsWith('已記提醒，明天08點00分'));
  });

  testWidgets('workout pad counts sets and moves to next exercise', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('訓練組數'));
    await tester.pumpAndSettle();
    final pad = find.byType(BlackoutPad);
    await tester.tap(pad);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(pad);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.longPress(pad);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(pad);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('workout-summary'))).data,
      '動作1 2 組 · 動作2 1 組',
    );
    expect(fb.said, containsAllInOrder(['第1組', '第2組', '下一個動作', '第1組']));
  });

  testWidgets('remote Volume Up logs a set', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('訓練組數'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeUp);
    await tester.pumpAndSettle();
    expect(find.text('動作1 1 組'), findsOneWidget);
  });
}
