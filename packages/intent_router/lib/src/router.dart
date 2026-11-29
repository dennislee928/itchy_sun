import 'intent.dart';
import 'numerals.dart';
import 'time_parser.dart';

/// One keyword rule. Rules are evaluated in order; the first prefix match
/// wins (confidence 0.95), otherwise the best "contains" match (0.7).
class IntentRule {
  const IntentRule(this.kind, this.keywords, {this.name});

  final IntentKind kind;
  final List<String> keywords;
  final String? name;
}

const defaultRules = <IntentRule>[
  IntentRule(IntentKind.reminder, [
    '提醒我',
    '提醒',
    '記得',
    '別忘了',
    '不要忘記',
    'remind me',
    'remind',
  ], name: 'reminder'),
  IntentRule(IntentKind.todo, [
    '待辦',
    '要做',
    '代辦',
    'todo',
    'to do',
    'task',
    '買',
  ], name: 'todo'),
  IntentRule(IntentKind.workout, [
    '訓練',
    '健身',
    'workout',
    'gym',
  ], name: 'workout'),
  IntentRule(IntentKind.idea, ['想法', '點子', '靈感', 'idea'], name: 'idea'),
  IntentRule(IntentKind.journal, [
    '日記',
    '心情',
    '今天覺得',
    'journal',
    'diary',
  ], name: 'journal'),
];

final _workoutWeight = RegExp(
  '$numberPattern\\s*(公斤|kg|磅|lb|lbs)',
  caseSensitive: false,
);
final _workoutReps = RegExp(
  '$numberPattern\\s*(下|次|reps?)',
  caseSensitive: false,
);
// Without a keyword, counts must use digits: avoids "休息一下" == 1 rep.
final _strictCount = RegExp(
  r'(\d+\s*(下|次|reps?|組|sets?))|([x×*]\s*\d+)',
  caseSensitive: false,
);
final _workoutRepsX = RegExp(r'[x×*]\s*(\d+)', caseSensitive: false);
final _workoutSets = RegExp(
  '$numberPattern\\s*(組|sets?)',
  caseSensitive: false,
);

class IntentRouter {
  IntentRouter({List<IntentRule>? rules, DateTime Function()? clock})
    : rules = rules ?? defaultRules,
      _clock = clock ?? DateTime.now;

  final List<IntentRule> rules;
  final DateTime Function() _clock;

  RoutedIntent route(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      return const RoutedIntent(
        kind: IntentKind.inbox,
        text: '',
        confidence: 0,
      );
    }
    final lower = text.toLowerCase();
    final now = _clock();

    // 1. Explicit trigger keyword at the start.
    for (final rule in rules) {
      for (final kw in rule.keywords) {
        if (lower.startsWith(kw)) {
          final body = _stripLead(text.substring(kw.length));
          return _build(rule, body.isEmpty ? text : body, text, 0.95, now);
        }
      }
    }

    // 2. Workout shape without keyword: "深蹲 60 公斤 5 下".
    final workout = _parseWorkout(text);
    if (workout != null &&
        (workout.weightKg != null || _strictCount.hasMatch(text))) {
      return RoutedIntent(
        kind: IntentKind.workout,
        text: text,
        confidence: 0.85,
        workout: workout,
        matchedRule: 'workout-shape',
      );
    }

    // 3. Keyword anywhere.
    for (final rule in rules) {
      for (final kw in rule.keywords) {
        if (kw.length > 1 && lower.contains(kw)) {
          return _build(rule, text, text, 0.7, now);
        }
      }
    }

    // 4. A due time alone implies a reminder.
    final due = parseDue(text, now, requireTime: true);
    if (due != null) {
      return RoutedIntent(
        kind: IntentKind.reminder,
        text: text,
        confidence: 0.6,
        due: due,
        matchedRule: 'due-only',
      );
    }

    // 5. Long free text reads as journal; short goes to inbox.
    return RoutedIntent(
      kind: text.runes.length >= 40 ? IntentKind.journal : IntentKind.inbox,
      text: text,
      confidence: 0.3,
      matchedRule: 'fallback',
    );
  }

  RoutedIntent _build(
    IntentRule rule,
    String body,
    String full,
    double conf,
    DateTime now,
  ) {
    return RoutedIntent(
      kind: rule.kind,
      text: body,
      confidence: conf,
      due: rule.kind == IntentKind.reminder || rule.kind == IntentKind.todo
          ? parseDue(full, now)
          : null,
      workout: rule.kind == IntentKind.workout ? _parseWorkout(body) : null,
      matchedRule: rule.name,
    );
  }

  static String _stripLead(String s) =>
      s.replaceFirst(RegExp(r'^[\s:：,，、。]+'), '').trim();

  static WorkoutEntry? _parseWorkout(String text) {
    final w = _workoutWeight.firstMatch(text);
    final r = _workoutReps.firstMatch(text) ?? _workoutRepsX.firstMatch(text);
    final s = _workoutSets.firstMatch(text);
    if (w == null && r == null && s == null) return null;

    double? kg;
    if (w != null) {
      kg = parseNumber(w.group(1)!);
      final unit = w.group(2)!.toLowerCase();
      if (kg != null && (unit.startsWith('lb') || unit == '磅')) {
        kg = double.parse((kg * 0.45359237).toStringAsFixed(1));
      }
    }
    final firstIdx = [
      w?.start,
      r?.start,
      s?.start,
    ].whereType<int>().reduce((a, b) => a < b ? a : b);
    final exercise = _stripLead(text.substring(0, firstIdx));
    return WorkoutEntry(
      exercise: exercise.isEmpty ? null : exercise,
      weightKg: kg,
      reps: r == null ? null : parseNumber(r.group(1)!)?.round(),
      sets: s == null ? null : parseNumber(s.group(1)!)?.round(),
    );
  }
}
