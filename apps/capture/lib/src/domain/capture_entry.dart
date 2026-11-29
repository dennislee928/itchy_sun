import 'package:intent_router/intent_router.dart';

/// Where the capture happened. Drives defaults (confirmation verbosity, theme).
enum CaptureMode { ride, workout, night, manual }

enum CaptureSource { voice, button, typed }

class CaptureEntry {
  const CaptureEntry({
    required this.id,
    required this.createdAt,
    required this.mode,
    required this.source,
    required this.text,
    required this.kind,
    this.confidence = 1,
    this.due,
    this.workout,
    this.done = false,
  });

  final String id;
  final DateTime createdAt;
  final CaptureMode mode;
  final CaptureSource source;
  final String text;
  final IntentKind kind;
  final double confidence;
  final DateTime? due;

  /// Free-form workout payload (see `WorkoutSession.toJson`).
  final Map<String, Object?>? workout;
  final bool done;

  /// Low-confidence routing should be confirmed in the morning review.
  bool get needsReview =>
      !done && (kind == IntentKind.inbox || confidence < 0.6);

  CaptureEntry copyWith({
    IntentKind? kind,
    bool? done,
    DateTime? due,
    double? confidence,
  }) => CaptureEntry(
    id: id,
    createdAt: createdAt,
    mode: mode,
    source: source,
    text: text,
    kind: kind ?? this.kind,
    confidence: confidence ?? this.confidence,
    due: due ?? this.due,
    workout: workout,
    done: done ?? this.done,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'mode': mode.name,
    'source': source.name,
    'text': text,
    'kind': kind.name,
    'confidence': confidence,
    'due': due?.toIso8601String(),
    'workout': workout,
    'done': done,
  };

  factory CaptureEntry.fromJson(Map<String, Object?> j) => CaptureEntry(
    id: j['id']! as String,
    createdAt: DateTime.parse(j['createdAt']! as String),
    mode: CaptureMode.values.byName(j['mode']! as String),
    source: CaptureSource.values.byName(j['source']! as String),
    text: j['text']! as String,
    kind: IntentKind.values.byName(j['kind']! as String),
    confidence: (j['confidence'] as num?)?.toDouble() ?? 1,
    due: j['due'] == null ? null : DateTime.parse(j['due']! as String),
    workout: (j['workout'] as Map?)?.cast<String, Object?>(),
    done: (j['done'] as bool?) ?? false,
  );
}
