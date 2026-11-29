/// Hour-of-week (Monday 00:00 = 0) in Asia/Taipei (UTC+8, no DST).
int hourOfWeek(DateTime at) {
  final t = at.toUtc().add(const Duration(hours: 8));
  return (t.weekday - 1) * 24 + t.hour;
}

/// Running mean occupancy ratio per hour-of-week. Mirrors edge-proxy.
class Baseline {
  Baseline({List<double>? mean, List<int>? n})
    : mean = mean ?? List.filled(168, 0),
      n = n ?? List.filled(168, 0);

  final List<double> mean;
  final List<int> n;

  Baseline add(DateTime at, double ratio, {int maxN = 600}) {
    final i = hourOfWeek(at);
    final m = List.of(mean);
    final c = List.of(n);
    final k = c[i] + 1 > maxN ? maxN : c[i] + 1;
    m[i] = m[i] + (ratio - m[i]) / k;
    c[i] = k;
    return Baseline(mean: m, n: c);
  }

  List<double?> forecast(DateTime from, int hours) => [
    for (var h = 0; h < hours; h++)
      if (n[hourOfWeek(from.add(Duration(hours: h)))] > 0)
        mean[hourOfWeek(from.add(Duration(hours: h)))]
      else
        null,
  ];

  Map<String, Object?> toJson() => {'mean': mean, 'n': n};
  factory Baseline.fromJson(Map<String, Object?> j) => Baseline(
    mean: [for (final x in j['mean']! as List) (x as num).toDouble()],
    n: [for (final x in j['n']! as List) (x as num).toInt()],
  );
}
