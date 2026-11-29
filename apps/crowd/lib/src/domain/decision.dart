enum Verdict { goNow, wait, bestLater, unknown }

class Decision {
  const Decision(
    this.verdict, {
    this.waitMinutes = 0,
    this.expectedRatio,
    this.reason = '',
  });
  final Verdict verdict;
  final int waitMinutes;

  /// Expected occupancy when you'd arrive.
  final double? expectedRatio;
  final String reason;

  String get headline => switch (verdict) {
    Verdict.goNow => '現在出發',
    Verdict.wait => '$waitMinutes 分鐘後出發',
    Verdict.bestLater => '$waitMinutes 分鐘後人最少',
    Verdict.unknown => '資料不足',
  };
}

/// Decides when to leave so that the venue is below [threshold] on arrival.
///
/// [forecast] is hourly expected ratio starting at the current hour (from the
/// proxy or the local baseline). The live reading's deviation from forecast
/// ("today is busier than usual") is carried forward, decaying over 2 h.
Decision decide({
  required DateTime now,
  required double? liveRatio,
  required List<double?> forecast,
  required int commuteMinutes,
  double threshold = 0.6,
  int horizonMinutes = 180,
  int step = 15,
}) {
  double? expectedAt(int minutesFromNow) {
    final t = now.add(Duration(minutes: minutesFromNow));
    final h =
        t
            .difference(DateTime(now.year, now.month, now.day, now.hour))
            .inMinutes /
        60.0;
    final i = h.floor();
    double? base;
    if (i < forecast.length && forecast[i] != null) {
      final a = forecast[i]!;
      final b = i + 1 < forecast.length && forecast[i + 1] != null
          ? forecast[i + 1]!
          : a;
      base = a + (b - a) * (h - i);
    }
    if (liveRatio == null) return base;
    if (base == null) return minutesFromNow <= 30 ? liveRatio : null;
    final now0 = forecast.isNotEmpty && forecast[0] != null
        ? forecast[0]!
        : base;
    final anomaly =
        (liveRatio - now0) * (1 - (minutesFromNow / 120).clamp(0, 1));
    return (base + anomaly).clamp(0, 1.5);
  }

  final arriveNow = expectedAt(commuteMinutes);
  if (arriveNow == null) {
    return const Decision(Verdict.unknown, reason: '沒有即時人數或歷史基準');
  }
  if (arriveNow <= threshold) {
    return Decision(
      Verdict.goNow,
      expectedRatio: arriveNow,
      reason: '抵達時約 ${(arriveNow * 100).round()}%',
    );
  }

  var bestWait = 0;
  var best = arriveNow;
  for (var w = step; w <= horizonMinutes; w += step) {
    final r = expectedAt(w + commuteMinutes);
    if (r == null) continue;
    if (r <= threshold) {
      return Decision(
        Verdict.wait,
        waitMinutes: w,
        expectedRatio: r,
        reason: '抵達時約 ${(r * 100).round()}%',
      );
    }
    if (r < best - 0.02) {
      best = r;
      bestWait = w;
    }
  }
  if (bestWait == 0) {
    return Decision(
      Verdict.goNow,
      expectedRatio: arriveNow,
      reason: '接下來都很擁擠（約 ${(arriveNow * 100).round()}%）',
    );
  }
  return Decision(
    Verdict.bestLater,
    waitMinutes: bestWait,
    expectedRatio: best,
    reason: '最低約 ${(best * 100).round()}%',
  );
}
