import 'package:intent_router/intent_router.dart';

class SetLog {
  const SetLog({required this.at, this.weightKg, this.reps});
  final DateTime at;
  final double? weightKg;
  final int? reps;

  SetLog copyWith({double? weightKg, int? reps}) => SetLog(
    at: at,
    weightKg: weightKg ?? this.weightKg,
    reps: reps ?? this.reps,
  );

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'kg': weightKg,
    'reps': reps,
  };
}

class ExerciseLog {
  ExerciseLog({this.name, List<SetLog>? sets}) : sets = sets ?? [];
  String? name;
  final List<SetLog> sets;

  Map<String, Object?> toJson() => {
    'name': name,
    'sets': [for (final s in sets) s.toJson()],
  };
}

/// Button-first workout counter: a press logs a set (copying the previous
/// set's weight/reps), a long press moves to the next exercise, and an
/// optional voice note ("深蹲 60 公斤 5 下") fills in details.
class WorkoutSession {
  WorkoutSession({required this.startedAt}) : exercises = [ExerciseLog()];

  final DateTime startedAt;
  final List<ExerciseLog> exercises;
  final _history = <void Function()>[];

  ExerciseLog get current => exercises.last;
  int get totalSets => exercises.fold(0, (n, e) => n + e.sets.length);

  /// Logs one set; returns the set number within the current exercise.
  int tapSet(DateTime at) {
    final prev = current.sets.lastOrNull;
    current.sets.add(
      SetLog(at: at, weightKg: prev?.weightKg, reps: prev?.reps),
    );
    final ex = current;
    _history.add(() => ex.sets.removeLast());
    return current.sets.length;
  }

  /// Starts the next exercise. No-op if the current one is still empty
  /// (just renames it).
  void nextExercise({String? name}) {
    if (current.sets.isEmpty) {
      final old = current.name;
      final ex = current;
      if (name != null) current.name = name;
      _history.add(() => ex.name = old);
      return;
    }
    exercises.add(ExerciseLog(name: name));
    _history.add(exercises.removeLast);
  }

  /// Applies a parsed voice note.
  void applyVoice(WorkoutEntry w, DateTime at) {
    if (w.exercise != null &&
        current.name != null &&
        w.exercise != current.name) {
      nextExercise(name: w.exercise);
    } else if (w.exercise != null && current.name == null) {
      final ex = current;
      current.name = w.exercise;
      _history.add(() => ex.name = null);
    }
    final n = w.sets ?? (current.sets.isEmpty ? 1 : 0);
    if (n == 0 && current.sets.isNotEmpty) {
      // Detail for the set just done.
      final i = current.sets.length - 1;
      final before = current.sets[i];
      final ex = current;
      current.sets[i] = before.copyWith(weightKg: w.weightKg, reps: w.reps);
      _history.add(() => ex.sets[i] = before);
      return;
    }
    for (var k = 0; k < n; k++) {
      current.sets.add(SetLog(at: at, weightKg: w.weightKg, reps: w.reps));
      final ex = current;
      _history.add(() => ex.sets.removeLast());
    }
  }

  bool undo() {
    if (_history.isEmpty) return false;
    _history.removeLast()();
    return true;
  }

  /// "深蹲 3 組 · 臥推 2 組" (unnamed exercises are numbered).
  String summary() {
    final parts = <String>[];
    for (var i = 0; i < exercises.length; i++) {
      final e = exercises[i];
      if (e.sets.isEmpty) continue;
      parts.add('${e.name ?? '動作${i + 1}'} ${e.sets.length} 組');
    }
    return parts.isEmpty ? '尚未記錄' : parts.join(' · ');
  }

  Map<String, Object?> toJson() => {
    'startedAt': startedAt.toIso8601String(),
    'exercises': [
      for (final e in exercises)
        if (e.sets.isNotEmpty) e.toJson(),
    ],
  };
}
