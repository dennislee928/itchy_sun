import 'package:capture/src/domain/capture_entry.dart';
import 'package:capture/src/domain/confirmation.dart';
import 'package:capture/src/domain/workout_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intent_router/intent_router.dart';

void main() {
  final t0 = DateTime(2026, 11, 29, 18);

  group('WorkoutSession', () {
    test('tap counts sets and copies previous details', () {
      final s = WorkoutSession(startedAt: t0);
      s.applyVoice(
        const WorkoutEntry(exercise: '深蹲', weightKg: 60, reps: 5),
        t0,
      );
      expect(s.current.sets, hasLength(1));
      expect(s.tapSet(t0), 2);
      expect(s.current.sets.last.weightKg, 60);
      expect(s.current.sets.last.reps, 5);
      expect(s.summary(), '深蹲 2 組');
    });

    test('long press moves on; empty exercise is not duplicated', () {
      final s = WorkoutSession(startedAt: t0);
      s.nextExercise(); // no sets yet: no new exercise
      expect(s.exercises, hasLength(1));
      s.tapSet(t0);
      s.nextExercise(name: '臥推');
      s.tapSet(t0);
      s.tapSet(t0);
      expect(s.summary(), '動作1 1 組 · 臥推 2 組');
      expect(s.totalSets, 3);
    });

    test('voice detail after a tap amends the last set', () {
      final s = WorkoutSession(startedAt: t0);
      s.tapSet(t0);
      s.applyVoice(const WorkoutEntry(weightKg: 40, reps: 10), t0);
      expect(s.current.sets, hasLength(1));
      expect(s.current.sets.single.weightKg, 40);
    });

    test('voice with a new exercise name starts a new exercise', () {
      final s = WorkoutSession(startedAt: t0);
      s.applyVoice(const WorkoutEntry(exercise: '深蹲', sets: 3), t0);
      s.applyVoice(const WorkoutEntry(exercise: '划船', reps: 12), t0);
      expect(s.summary(), '深蹲 3 組 · 划船 1 組');
    });

    test('undo reverts in order', () {
      final s = WorkoutSession(startedAt: t0);
      s.tapSet(t0);
      s.nextExercise(name: 'B');
      s.tapSet(t0);
      expect(s.undo(), isTrue);
      expect(s.undo(), isTrue);
      expect(s.exercises, hasLength(1));
      expect(s.undo(), isTrue);
      expect(s.totalSets, 0);
      expect(s.undo(), isFalse);
    });

    test('json excludes empty exercises', () {
      final s = WorkoutSession(startedAt: t0)..tapSet(t0);
      s.nextExercise();
      expect((s.toJson()['exercises']! as List).length, 1);
    });
  });

  group('confirmation', () {
    CaptureEntry e(CaptureMode m, {DateTime? due, String text = '繳電話費'}) =>
        CaptureEntry(
          id: '1',
          createdAt: t0,
          mode: m,
          source: CaptureSource.voice,
          text: text,
          kind: due != null ? IntentKind.reminder : IntentKind.todo,
          due: due,
        );

    test(
      'night is minimal',
      () => expect(confirmationFor(e(CaptureMode.night)), '好'),
    );
    test('due time spoken', () {
      expect(
        confirmationFor(e(CaptureMode.ride, due: DateTime(2026, 11, 30, 8, 5))),
        '已記提醒，明天08點05分',
      );
    });
    test('ride echoes truncated text', () {
      expect(
        confirmationFor(e(CaptureMode.ride, text: '一二三四五六七八九十一二三四')),
        '已記待辦：一二三四五六七八九十一二…',
      );
    });
  });

  test('CaptureEntry json round-trip and needsReview', () {
    final x = CaptureEntry(
      id: 'a',
      createdAt: t0,
      mode: CaptureMode.ride,
      source: CaptureSource.voice,
      text: 'hi',
      kind: IntentKind.inbox,
      confidence: 0.3,
      due: t0,
      workout: const {'kg': 1},
    );
    final y = CaptureEntry.fromJson(x.toJson());
    expect(y.toJson(), x.toJson());
    expect(y.needsReview, isTrue);
    expect(
      y.copyWith(kind: IntentKind.todo, confidence: 1).needsReview,
      isFalse,
    );
  });
}
