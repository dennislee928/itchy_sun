/// Where a sleep record came from, highest priority first.
enum SourceKind { manual, garmin, wearable, phoneInBed, stepsGap }

enum Stage { asleep, deep, light, rem, awake, inBed }

class Segment {
  const Segment(
    this.start,
    this.end,
    this.stage,
    this.kind, {
    this.sourceName = '',
  });
  final DateTime start;
  final DateTime end;
  final Stage stage;
  final SourceKind kind;
  final String sourceName;

  Duration get duration => end.difference(start);
  bool get isSleep => stage != Stage.awake && stage != Stage.inBed;

  Map<String, Object?> toJson() => {
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'stage': stage.name,
    'kind': kind.name,
    'sourceName': sourceName,
  };

  factory Segment.fromJson(Map<String, Object?> j) => Segment(
    DateTime.parse(j['start']! as String),
    DateTime.parse(j['end']! as String),
    Stage.values.byName(j['stage']! as String),
    SourceKind.values.byName(j['kind']! as String),
    sourceName: (j['sourceName'] as String?) ?? '',
  );

  @override
  String toString() => 'Segment(${kind.name} ${stage.name} $start–$end)';
}

const _wearableHints = [
  'watch',
  'oura',
  'fitbit',
  'whoop',
  'samsung',
  'galaxy',
  'polar',
  'withings',
  'xiaomi',
  'mi fitness',
  'huawei',
  'amazfit',
  'zepp',
  'coros',
  'suunto',
];

/// Classifies a HealthKit / Health Connect source.
SourceKind classifySource({
  required String sourceName,
  String sourceId = '',
  String? deviceModel,
  bool ownApp = false,
}) {
  if (ownApp) return SourceKind.manual;
  final s = '$sourceName $sourceId ${deviceModel ?? ''}'.toLowerCase();
  if (s.contains('garmin')) return SourceKind.garmin;
  if (_wearableHints.any(s.contains)) return SourceKind.wearable;
  return SourceKind.phoneInBed;
}

/// A night runs from 18:00 to 18:00 the next day; it is named by its first day.
DateTime nightOf(DateTime t) {
  final d = DateTime(t.year, t.month, t.day);
  return t.hour < 18 ? d.subtract(const Duration(days: 1)) : d;
}

({DateTime from, DateTime to}) nightWindow(DateTime night) {
  final from = DateTime(night.year, night.month, night.day, 18);
  return (from: from, to: from.add(const Duration(days: 1)));
}

typedef Interval = ({DateTime start, DateTime end});

List<Interval> union(Iterable<Interval> xs) {
  final s = xs.where((i) => i.end.isAfter(i.start)).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  final out = <Interval>[];
  for (final i in s) {
    if (out.isNotEmpty && !i.start.isAfter(out.last.end)) {
      final last = out.removeLast();
      out.add((
        start: last.start,
        end: i.end.isAfter(last.end) ? i.end : last.end,
      ));
    } else {
      out.add(i);
    }
  }
  return out;
}

/// Parts of [x] not covered by [cover] (both unions).
List<Interval> subtract(Interval x, List<Interval> cover) {
  var pieces = [x];
  for (final c in cover) {
    pieces = [
      for (final p in pieces) ...[
        if (c.end.isBefore(p.start) || !c.start.isBefore(p.end))
          p
        else ...[
          if (c.start.isAfter(p.start)) (start: p.start, end: c.start),
          if (c.end.isBefore(p.end)) (start: c.end, end: p.end),
        ],
      ],
    ];
  }
  return pieces;
}

Duration total(Iterable<Interval> xs) =>
    xs.fold(Duration.zero, (a, i) => a + i.end.difference(i.start));

class TimelinePart {
  const TimelinePart(this.start, this.end, this.kind);
  final DateTime start;
  final DateTime end;
  final SourceKind kind;
}

class NightSummary {
  const NightSummary({
    required this.night,
    required this.timeline,
    required this.primary,
    required this.stages,
    required this.garminMissing,
  });

  final DateTime night;

  /// Asleep time, labelled with the source that covers it.
  final List<TimelinePart> timeline;
  final SourceKind? primary;

  /// Minutes per stage from the primary source (empty if it has no stages).
  final Map<Stage, int> stages;

  /// Garmin was expected (seen recently) but recorded nothing this night.
  final bool garminMissing;

  Duration get asleep =>
      timeline.fold(Duration.zero, (a, p) => a + p.end.difference(p.start));
  DateTime? get bedtime => timeline.isEmpty ? null : timeline.first.start;
  DateTime? get wake => timeline.isEmpty ? null : timeline.last.end;
  Set<SourceKind> get kinds => {for (final p in timeline) p.kind};
  bool get backfilled => timeline.any((p) => p.kind != primary);
}

/// Builds one night's timeline: the highest-priority source with ≥ 60 min
/// of sleep is primary; lower-priority sources only fill holes ≥ 20 min
/// within 90 min of the primary span (so a long "no steps" window cannot
/// invent extra sleep). Phone in-bed time never backfills.
NightSummary mergeNight(
  DateTime night,
  Iterable<Segment> all, {
  bool expectGarmin = false,
}) {
  final w = nightWindow(night);
  Interval clip(Segment s) => (
    start: s.start.isBefore(w.from) ? w.from : s.start,
    end: s.end.isAfter(w.to) ? w.to : s.end,
  );
  final inNight = all
      .where((s) => s.end.isAfter(w.from) && s.start.isBefore(w.to))
      .toList();

  final byKind = <SourceKind, List<Interval>>{};
  for (final k in SourceKind.values) {
    final segs = inNight.where(
      (s) =>
          s.kind == k &&
          (s.isSleep || (k == SourceKind.phoneInBed && s.stage == Stage.inBed)),
    );
    final u = union(segs.map(clip));
    if (u.isNotEmpty) byKind[k] = u;
  }

  SourceKind? primary;
  for (final k in SourceKind.values) {
    if ((byKind[k] != null) &&
        total(byKind[k]!) >= const Duration(minutes: 60)) {
      primary = k;
      break;
    }
  }
  primary ??= byKind.keys.isEmpty
      ? null
      : byKind.keys.reduce((a, b) => a.index < b.index ? a : b);

  final parts = <TimelinePart>[];
  if (primary != null) {
    final base = byKind[primary]!;
    var covered = List.of(base);
    parts.addAll(base.map((i) => TimelinePart(i.start, i.end, primary!)));
    final span = (
      start: base.first.start.subtract(const Duration(minutes: 90)),
      end: base.last.end.add(const Duration(minutes: 90)),
    );
    // Phone "in bed" is not sleep: usable as primary only, never as backfill.
    for (final k in SourceKind.values.where(
      (k) => k.index > primary!.index && k != SourceKind.phoneInBed,
    )) {
      for (final i in byKind[k] ?? const <Interval>[]) {
        final within = subtract(i, [
          (start: w.from, end: span.start),
          (start: span.end, end: w.to),
        ]);
        for (final piece in within.expand((p) => subtract(p, covered))) {
          if (piece.end.difference(piece.start) >=
              const Duration(minutes: 20)) {
            parts.add(TimelinePart(piece.start, piece.end, k));
            covered = union([...covered, piece]);
          }
        }
      }
    }
  }
  parts.sort((a, b) => a.start.compareTo(b.start));

  final stages = <Stage, int>{};
  if (primary != null) {
    for (final s in inNight.where(
      (s) =>
          s.kind == primary &&
          s.stage != Stage.asleep &&
          s.stage != Stage.inBed,
    )) {
      final c = clip(s);
      stages[s.stage] =
          (stages[s.stage] ?? 0) + c.end.difference(c.start).inMinutes;
    }
  }

  return NightSummary(
    night: night,
    timeline: parts,
    primary: primary,
    stages: stages,
    garminMissing: expectGarmin && byKind[SourceKind.garmin] == null,
  );
}

class StepSample {
  const StepSample(this.start, this.end, this.count);
  final DateTime start;
  final DateTime end;
  final int count;
}

/// Longest stretch between 20:00 and 11:00, bounded by activity on both
/// sides, with no step sample above [activeSteps] (bathroom trips
/// tolerated), if ≥ [minSleep].
Segment? inferFromSteps(
  DateTime night,
  List<StepSample> steps, {
  int activeSteps = 30,
  Duration minSleep = const Duration(hours: 3),
}) {
  final from = DateTime(night.year, night.month, night.day, 20);
  final to = DateTime(night.year, night.month, night.day + 1, 11);
  final active =
      steps
          .where(
            (s) =>
                s.count > activeSteps &&
                s.end.isAfter(from) &&
                s.start.isBefore(to),
          )
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  // A gap counts only when bounded by activity on both sides: no samples at
  // all (phone left behind, no data) must not look like 15 h of sleep.
  Interval? best;
  for (var i = 0; i + 1 < active.length; i++) {
    final gapStart = active
        .take(i + 1)
        .map((s) => s.end)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final gapEnd = active[i + 1].start;
    if (!gapEnd.isAfter(gapStart)) continue;
    final gap = (start: gapStart, end: gapEnd);
    if (best == null ||
        gap.end.difference(gap.start) > best.end.difference(best.start)) {
      best = gap;
    }
  }
  if (best == null || best.end.difference(best.start) < minSleep) return null;
  // Falling asleep / waking take a while: trim 15 min each side.
  return Segment(
    best.start.add(const Duration(minutes: 15)),
    best.end.subtract(const Duration(minutes: 15)),
    Stage.asleep,
    SourceKind.stepsGap,
    sourceName: 'steps',
  );
}
