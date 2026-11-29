import 'package:fsrs/fsrs.dart' as f;

/// A reviewable unit: a CVE note, an exam concept, a captured idea…
class StudyItem {
  StudyItem({
    required this.id,
    required this.front,
    this.back = '',
    this.tags = const [],
    required this.card,
    this.lapses = 0,
    this.reviews = 0,
  });

  final String id;
  final String front;
  final String back;
  final List<String> tags;
  final f.Card card;

  /// Times the item was forgotten after reaching the Review state.
  final int lapses;
  final int reviews;

  DateTime get due => card.due;

  StudyItem copyWith({f.Card? card, int? lapses, int? reviews}) => StudyItem(
    id: id,
    front: front,
    back: back,
    tags: tags,
    card: card ?? this.card,
    lapses: lapses ?? this.lapses,
    reviews: reviews ?? this.reviews,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'front': front,
    'back': back,
    'tags': tags,
    'card': card.toMap(),
    'lapses': lapses,
    'reviews': reviews,
  };

  factory StudyItem.fromJson(Map<String, Object?> j) => StudyItem(
    id: j['id']! as String,
    front: j['front']! as String,
    back: (j['back'] as String?) ?? '',
    tags: ((j['tags'] as List<Object?>?) ?? const []).cast<String>(),
    card: f.Card.fromMap(Map<String, dynamic>.from(j['card']! as Map)),
    lapses: (j['lapses'] as int?) ?? 0,
    reviews: (j['reviews'] as int?) ?? 0,
  );
}
