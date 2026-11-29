/// The bucket a capture is routed to.
enum IntentKind { reminder, todo, workout, idea, journal, inbox }

/// A parsed workout entry such as "深蹲 60 公斤 5 下" or "bench 80kg x 8".
class WorkoutEntry {
  const WorkoutEntry({this.exercise, this.weightKg, this.reps, this.sets});

  final String? exercise;
  final double? weightKg;
  final int? reps;
  final int? sets;

  @override
  bool operator ==(Object other) =>
      other is WorkoutEntry &&
      other.exercise == exercise &&
      other.weightKg == weightKg &&
      other.reps == reps &&
      other.sets == sets;

  @override
  int get hashCode => Object.hash(exercise, weightKg, reps, sets);

  @override
  String toString() =>
      'WorkoutEntry($exercise, ${weightKg}kg, reps=$reps, sets=$sets)';
}

/// Result of routing a capture.
class RoutedIntent {
  const RoutedIntent({
    required this.kind,
    required this.text,
    required this.confidence,
    this.due,
    this.workout,
    this.matchedRule,
  });

  final IntentKind kind;

  /// Body with the trigger keyword stripped.
  final String text;

  /// 0..1; rules with an explicit trigger keyword score highest.
  final double confidence;
  final DateTime? due;
  final WorkoutEntry? workout;
  final String? matchedRule;

  @override
  String toString() =>
      'RoutedIntent($kind, "$text", conf=$confidence, due=$due, $workout)';
}
