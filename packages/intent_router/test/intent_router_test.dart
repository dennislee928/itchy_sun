import 'package:flutter_test/flutter_test.dart';
import 'package:intent_router/intent_router.dart';

void main() {
  // Sunday 2026-11-29 10:00 local.
  final now = DateTime(2026, 11, 29, 10, 0);
  final router = IntentRouter(clock: () => now);

  group('parseZhNumber', () {
    test('basic numerals', () {
      expect(parseZhNumber('十二'), 12);
      expect(parseZhNumber('二十五'), 25);
      expect(parseZhNumber('十'), 10);
      expect(parseZhNumber('兩'), 2);
      expect(parseZhNumber('一百二'), 120);
      expect(parseZhNumber('一百零二'), 102);
      expect(parseZhNumber('一百一十'), 110);
      expect(parseZhNumber('15'), 15);
      expect(parseZhNumber('abc'), isNull);
    });
  });

  group('parseDue', () {
    test('明天下午三點半', () {
      expect(parseDue('明天下午三點半開會', now), DateTime(2026, 11, 30, 15, 30));
    });
    test('relative minutes', () {
      expect(parseDue('十分鐘後關火', now), DateTime(2026, 11, 29, 10, 10));
      expect(parseDue('in 2 hours call mom', now), DateTime(2026, 11, 29, 12));
    });
    test('english at pm', () {
      expect(parseDue('tomorrow at 5pm', now), DateTime(2026, 11, 30, 17));
    });
    test('bare past time rolls to tomorrow', () {
      expect(parseDue('8點', now), DateTime(2026, 11, 30, 8));
    });
    test('今晚 default 21:00', () {
      expect(parseDue('今晚', now), DateTime(2026, 11, 29, 21));
    });
    test('nothing', () {
      expect(parseDue('隨便說說', now), isNull);
    });
  });

  group('IntentRouter', () {
    test('reminder prefix with due', () {
      final r = router.route('提醒我明天早上八點繳電話費');
      expect(r.kind, IntentKind.reminder);
      expect(r.due, DateTime(2026, 11, 30, 8));
      expect(r.confidence, greaterThan(0.9));
      expect(r.text, startsWith('明天'));
    });

    test('todo via 買', () {
      final r = router.route('買牛奶跟雞蛋');
      expect(r.kind, IntentKind.todo);
      expect(r.text, '牛奶跟雞蛋');
    });

    test('workout shape without keyword', () {
      final r = router.route('深蹲 60 公斤 5 下');
      expect(r.kind, IntentKind.workout);
      expect(
        r.workout,
        const WorkoutEntry(exercise: '深蹲', weightKg: 60, reps: 5),
      );
    });

    test('workout english with lbs and x reps', () {
      final r = router.route('bench 135 lbs x 8');
      expect(r.kind, IntentKind.workout);
      expect(r.workout!.weightKg, 61.2);
      expect(r.workout!.reps, 8);
      expect(r.workout!.exercise, 'bench');
    });

    test('idea keyword anywhere', () {
      expect(router.route('剛剛有個點子關於騎車').kind, IntentKind.idea);
    });

    test('due-only becomes reminder', () {
      final r = router.route('下午三點牙醫');
      expect(r.kind, IntentKind.reminder);
      expect(r.due, DateTime(2026, 11, 29, 15));
    });

    test('short unknown goes to inbox, long to journal', () {
      expect(router.route('嗯').kind, IntentKind.inbox);
      expect(
        router.route('今天騎車的時候一直在想工作的事情，覺得最近壓力有點大，需要好好休息一下然後再重新規劃下個月的目標').kind,
        IntentKind.journal,
      );
    });

    test('colloquial 一下 is not a rep count', () {
      expect(router.route('等一下打給他').kind, isNot(IntentKind.workout));
    });

    test('digit sets without keyword', () {
      final r = router.route('引體向上 3 組');
      expect(r.kind, IntentKind.workout);
      expect(r.workout!.sets, 3);
    });

    test('empty', () {
      expect(router.route('  ').kind, IntentKind.inbox);
    });
  });
}
