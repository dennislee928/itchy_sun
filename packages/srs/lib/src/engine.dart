import 'package:fsrs/fsrs.dart' as f;

import 'study_item.dart';

/// Wraps an FSRS [f.Scheduler] with a clock, lapse tracking and a
/// weakness-ordered review queue.
class SrsEngine {
  SrsEngine({
    f.Scheduler? scheduler,
    DateTime Function()? clock,
    this.desiredRetention = 0.9,
  }) : scheduler =
           scheduler ??
           f.Scheduler(
             desiredRetention: desiredRetention,
             enableFuzzing: false,
           ),
       _clock = clock ?? DateTime.now;

  final f.Scheduler scheduler;
  final double desiredRetention;
  final DateTime Function() _clock;

  DateTime get nowUtc => _clock().toUtc();

  /// Creates a new item that is due immediately.
  StudyItem newItem({
    required String id,
    required String front,
    String back = '',
    List<String> tags = const [],
  }) {
    final now = nowUtc;
    return StudyItem(
      id: id,
      front: front,
      back: back,
      tags: tags,
      card: f.Card(cardId: _stableId(id), due: now),
    );
  }

  StudyItem review(StudyItem item, f.Rating rating, {Duration? took}) {
    final wasReview = item.card.state == f.State.review;
    final result = scheduler.reviewCard(
      item.card,
      rating,
      reviewDateTime: nowUtc,
      reviewDuration: took?.inMilliseconds,
    );
    return item.copyWith(
      card: result.card,
      reviews: item.reviews + 1,
      lapses: item.lapses + (wasReview && rating == f.Rating.again ? 1 : 0),
    );
  }

  double retrievability(StudyItem item) =>
      scheduler.getCardRetrievability(item.card, currentDateTime: nowUtc);

  /// Higher = weaker. Combines forgetting history, intrinsic difficulty and
  /// how far recall probability has dropped below the target.
  double weakness(StudyItem item) {
    final difficulty = item.card.difficulty ?? 5.0; // FSRS range 1..10
    final r = item.card.lastReview == null ? 0.0 : retrievability(item);
    final retentionGap = (desiredRetention - r).clamp(0.0, 1.0);
    return item.lapses * 2.0 + difficulty / 10.0 + retentionGap * 3.0;
  }

  /// Items due now, weakest first (ties: earliest due). New items come
  /// after weak reviews but are capped by [newLimit].
  List<StudyItem> queue(
    Iterable<StudyItem> items, {
    int limit = 20,
    int newLimit = 5,
  }) {
    final now = nowUtc;
    final due = items.where((i) => !i.due.isAfter(now)).toList();
    final seen = due.where((i) => i.reviews > 0).toList()
      ..sort((a, b) {
        final w = weakness(b).compareTo(weakness(a));
        return w != 0 ? w : a.due.compareTo(b.due);
      });
    final fresh = due.where((i) => i.reviews == 0).take(newLimit);
    return [...seen, ...fresh].take(limit).toList();
  }

  /// Items whose lapse count marks them as weak spots.
  List<StudyItem> weakSpots(Iterable<StudyItem> items, {int minLapses = 2}) =>
      items.where((i) => i.lapses >= minLapses).toList()
        ..sort((a, b) => weakness(b).compareTo(weakness(a)));

  /// Next moment worth notifying about, or null when nothing is scheduled.
  DateTime? nextDue(Iterable<StudyItem> items) {
    DateTime? best;
    for (final i in items) {
      if (best == null || i.due.isBefore(best)) best = i.due;
    }
    return best;
  }

  static int _stableId(String id) {
    // FNV-1a 32-bit: deterministic across runs (String.hashCode is not).
    var h = 0x811c9dc5;
    for (final c in id.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h;
  }
}
