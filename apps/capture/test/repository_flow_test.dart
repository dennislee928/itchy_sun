import 'package:capture/src/data/capture_repository.dart';
import 'package:capture/src/domain/capture_entry.dart';
import 'package:capture/src/domain/capture_flow.dart';
import 'package:capture/src/services/feedback.dart';
import 'package:capture/src/services/speech.dart';
import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intent_router/intent_router.dart';

void main() {
  late DocumentStore store;
  late MemoryScheduler sched;
  late CaptureRepository repo;
  final now = DateTime(2026, 11, 29, 22, 30);

  setUp(() {
    store = DocumentStore(NativeDatabase.memory(), clock: () => now);
    sched = MemoryScheduler();
    repo = CaptureRepository(store: store, scheduler: sched, clock: () => now);
  });
  tearDown(() => store.close());

  test('reminder is saved and scheduled; quiet hours respected', () async {
    final e = await repo.captureText('提醒我半夜一點收衣服', mode: CaptureMode.night);
    expect(e.kind, IntentKind.reminder);
    // "一點" (01:00) → next day, inside 23–7 quiet hours → shifted to 07:00.
    final note = sched.scheduled.values.single;
    expect(note.at, DateTime(2026, 11, 30, 7));
    expect((await repo.all()).single.id, e.id);
  });

  test('done cancels; delete removes', () async {
    final e = await repo.captureText('提醒我明天九點開會', mode: CaptureMode.ride);
    expect(sched.scheduled, hasLength(1));
    await repo.setDone(e, true);
    expect(sched.scheduled, isEmpty);
    expect((await repo.all()).single.done, isTrue);
    await repo.delete(e);
    expect(await repo.all(), isEmpty);
  });

  test('reclassify fixes low-confidence inbox items', () async {
    final e = await repo.captureText('嗯那個', mode: CaptureMode.ride);
    expect(e.needsReview, isTrue);
    final fixed = await repo.reclassify(e, IntentKind.idea);
    expect(fixed.needsReview, isFalse);
    expect((await repo.all()).single.kind, IntentKind.idea);
  });

  group('CaptureFlow', () {
    test('heard → saved → confirmed', () async {
      final fb = RecordingFeedback();
      final flow = CaptureFlow(
        speech: FakeSpeechService(['買牛奶']),
        feedback: fb,
        repo: repo,
      );
      final partials = <String>[];
      final e = await flow.captureOnce(
        CaptureMode.ride,
        onPartial: partials.add,
      );
      expect(e!.kind, IntentKind.todo);
      expect(fb.said, ['已記待辦：牛奶']);
      expect(fb.ticks, 1);
      expect(partials, ['買牛奶']);
    });

    test('nothing heard: error cue, silent at night', () async {
      final fb = RecordingFeedback();
      final flow = CaptureFlow(
        speech: FakeSpeechService([null, null]),
        feedback: fb,
        repo: repo,
      );
      expect(await flow.captureOnce(CaptureMode.ride), isNull);
      expect(await flow.captureOnce(CaptureMode.night), isNull);
      expect(fb.errors, 2);
      expect(fb.said, ['沒聽到']);
      expect(await repo.all(), isEmpty);
    });
  });
}
