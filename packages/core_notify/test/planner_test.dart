import 'package:core_notify/core_notify.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 29, 20);
  const quiet = QuietHours(23, 7);

  test('quiet hours wrap midnight', () {
    expect(quiet.contains(DateTime(2026, 1, 1, 23, 30)), isTrue);
    expect(quiet.contains(DateTime(2026, 1, 1, 3)), isTrue);
    expect(quiet.contains(DateTime(2026, 1, 1, 7)), isFalse);
    expect(quiet.shift(DateTime(2026, 1, 1, 23, 30)), DateTime(2026, 1, 2, 7));
    expect(quiet.shift(DateTime(2026, 1, 2, 2)), DateTime(2026, 1, 2, 7));
    expect(QuietHours.none.contains(DateTime(2026, 1, 1, 3)), isFalse);
  });

  test('drops past notes and shifts quiet ones', () {
    final plan = planNotes(
      [
        PlannedNote(
          key: 'past',
          at: now.subtract(const Duration(hours: 1)),
          title: 'p',
        ),
        PlannedNote(key: 'late', at: DateTime(2026, 11, 30, 1), title: 'l'),
        PlannedNote(
          key: 'soon',
          at: now.add(const Duration(hours: 1)),
          title: 's',
        ),
      ],
      now: now,
      quiet: quiet,
    );
    expect(plan.map((n) => n.key), ['soon', 'late']);
    expect(plan.last.at, DateTime(2026, 11, 30, 7));
  });

  test('coalesces a group within the window', () {
    final notes = [
      for (var i = 0; i < 4; i++)
        PlannedNote(
          key: 'card$i',
          at: now.add(Duration(minutes: 10 + i * 5)),
          title: 'Card $i',
        ),
      PlannedNote(
        key: 'card-late',
        at: now.add(const Duration(hours: 3)),
        title: 'Late',
      ),
      PlannedNote(
        key: 'other',
        at: now.add(const Duration(minutes: 12)),
        title: 'O',
      ),
    ];
    final plan = planNotes(
      notes,
      now: now,
      groupOf: (n) => n.key.startsWith('card') ? 'srs' : null,
      summarize: (g, m) => '${m.length} cards to review',
    );
    expect(plan.map((n) => n.title), ['4 cards to review', 'O', 'Late']);
    expect(plan.first.body, 'Card 0 · Card 1 · Card 2');
  });

  test('stable ids are positive and deterministic', () {
    expect(stableNotificationId('a'), stableNotificationId('a'));
    expect(stableNotificationId('a'), isNot(stableNotificationId('b')));
    expect(stableNotificationId('reminder:xyz'), greaterThanOrEqualTo(0));
  });

  test('MemoryScheduler records', () async {
    final m = MemoryScheduler();
    await m.schedule(PlannedNote(key: 'k', at: now, title: 't'));
    await m.cancel('k');
    expect(m.scheduled, isEmpty);
  });
}
