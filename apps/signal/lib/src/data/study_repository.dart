import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:srs/srs.dart';

import '../domain/signal_item.dart';

/// Spaced-repetition cards made from intel items or free notes.
class StudyRepository {
  StudyRepository({
    required this.store,
    required this.engine,
    required this.scheduler,
    this.quiet = const QuietHours(23, 7),
  });

  static const cards = 'cards';
  static const notePrefix = 'srs:';

  final DocumentStore store;
  final SrsEngine engine;
  final NoteScheduler scheduler;
  final QuietHours quiet;

  Future<List<StudyItem>> all() async => [
    for (final d in await store.list(cards)) StudyItem.fromJson(d.data),
  ];

  Stream<List<StudyItem>> watch() => store
      .watch(cards)
      .map((docs) => [for (final d in docs) StudyItem.fromJson(d.data)]);

  /// Card from an advisory: front asks for recall, back holds the answer.
  Future<StudyItem> addFromItem(SignalItem it) async {
    final existing = await store.get(cards, it.id);
    if (existing != null) return StudyItem.fromJson(existing.data);
    final what = [
      if (it.packages.isNotEmpty) '受影響：${it.packages.take(3).join(', ')}',
      if (it.products.isNotEmpty) '產品：${it.products.first}',
      if (it.cwes.isNotEmpty) '弱點類型：${it.cwes.join(', ')}',
      if (it.score != null) 'CVSS ${it.score}',
      if (it.kev) '已被利用 (KEV)',
    ].join('\n');
    final card = engine.newItem(
      id: it.id,
      front: '${it.id}\n${it.title}\n\n這是什麼弱點？影響誰？怎麼修？',
      back: [
        what,
        if (it.summary.isNotEmpty) it.summary,
        if (it.url != null) it.url!,
      ].join('\n\n'),
      tags: [...it.cwes, if (it.kev) 'kev'],
    );
    await _save(card);
    await reschedule();
    return card;
  }

  Future<StudyItem> addNote(
    String front,
    String back, {
    List<String> tags = const [],
  }) async {
    final card = engine.newItem(
      id: 'note-${engine.nowUtc.microsecondsSinceEpoch}',
      front: front,
      back: back,
      tags: tags,
    );
    await _save(card);
    await reschedule();
    return card;
  }

  Future<StudyItem> review(StudyItem card, Rating rating) async {
    final next = engine.review(card, rating);
    await _save(next);
    await reschedule();
    return next;
  }

  Future<void> delete(StudyItem card) async {
    await store.delete(cards, card.id);
    await reschedule();
  }

  /// One coalesced notification per review burst, outside quiet hours.
  Future<List<PlannedNote>> reschedule({int horizon = 20}) async {
    final list = await all();
    final upcoming = list.where((c) => c.due.isAfter(engine.nowUtc)).toList()
      ..sort((a, b) => a.due.compareTo(b.due));
    final plan = planNotes(
      [
        for (final c in upcoming.take(horizon))
          PlannedNote(
            key: '$notePrefix${c.id}',
            at: c.due.toLocal(),
            title: c.front.split('\n').first,
          ),
      ],
      now: engine.nowUtc.toLocal(),
      quiet: quiet,
      groupOf: (_) => 'srs',
      window: const Duration(hours: 2),
      summarize: (_, m) => '${m.length} 張卡片待複習',
    );
    await scheduler.cancelAll();
    for (final n in plan) {
      await scheduler.schedule(n);
    }
    return plan;
  }

  Future<void> _save(StudyItem c) => store.put(cards, c.id, c.toJson());
}
