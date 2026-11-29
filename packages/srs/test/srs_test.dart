import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:srs/srs.dart';

void main() {
  var now = DateTime.utc(2026, 11, 29, 9);
  final engine = SrsEngine(clock: () => now);

  StudyItem graduate(StudyItem i) {
    // Good twice moves through the default 1m/10m learning steps.
    i = engine.review(i, Rating.good);
    now = now.add(const Duration(minutes: 11));
    i = engine.review(i, Rating.good);
    return i;
  }

  setUp(() => now = DateTime.utc(2026, 11, 29, 9));

  test('new item is due now and graduates to review', () {
    var i = engine.newItem(id: 'cve-2026-0001', front: 'What is CWE-79?');
    expect(engine.queue([i]), hasLength(1));
    i = graduate(i);
    expect(i.card.state, State.review);
    expect(i.due.isAfter(now), isTrue);
    expect(i.reviews, 2);
    expect(i.lapses, 0);
  });

  test('forgetting a review card counts a lapse and raises weakness', () {
    var a = graduate(engine.newItem(id: 'a', front: 'A'));
    final b = graduate(engine.newItem(id: 'b', front: 'B'));
    now = a.due.add(const Duration(days: 1));
    a = engine.review(a, Rating.again);
    expect(a.lapses, 1);
    expect(a.card.state, State.relearning);
    now = now.add(const Duration(days: 30));
    expect(engine.weakness(a), greaterThan(engine.weakness(b)));
    expect(engine.queue([b, a]).first.id, 'a');
  });

  test('queue caps new items and excludes future items', () {
    final items = [
      for (var k = 0; k < 10; k++) engine.newItem(id: 'n$k', front: '$k'),
    ];
    expect(engine.queue(items, newLimit: 3), hasLength(3));
    final future = graduate(engine.newItem(id: 'f', front: 'f'));
    expect(engine.queue([future]), isEmpty);
    expect(engine.nextDue([future]), future.due);
  });

  test('weakSpots filters by lapses', () {
    final weak = engine.newItem(id: 'w', front: 'w').copyWith(lapses: 3);
    final ok = engine.newItem(id: 'o', front: 'o');
    expect(engine.weakSpots([ok, weak]).map((e) => e.id), ['w']);
  });

  test('json round-trip', () {
    final i = graduate(engine.newItem(id: 'j', front: 'F', tags: ['owasp']));
    final back = StudyItem.fromJson(
      jsonDecode(jsonEncode(i.toJson())) as Map<String, Object?>,
    );
    expect(back.id, 'j');
    expect(back.tags, ['owasp']);
    expect(back.due, i.due);
    expect(back.card.state, i.card.state);
  });
}
