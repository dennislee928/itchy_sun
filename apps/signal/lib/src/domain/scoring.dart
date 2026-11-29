import 'dart:math' as math;

import 'signal_item.dart';

/// What the user cares about. Everything is matched case-insensitively.
class Watchlist {
  const Watchlist({
    this.keywords = const {},
    this.packages = const {},
    this.products = const {},
    this.cwes = const {},
    this.muted = const {},
    this.minScore = 0,
  });

  final Set<String> keywords;

  /// `npm/lodash`, or bare `lodash` to match any ecosystem.
  final Set<String> packages;
  final Set<String> products;
  final Set<String> cwes;

  /// Items mentioning any muted term are dropped as noise.
  final Set<String> muted;

  /// Advisories with a known score below this are noise unless watched.
  final double minScore;

  bool get isEmpty =>
      keywords.isEmpty && packages.isEmpty && products.isEmpty && cwes.isEmpty;

  Map<String, Object?> toJson() => {
    'keywords': keywords.toList(),
    'packages': packages.toList(),
    'products': products.toList(),
    'cwes': cwes.toList(),
    'muted': muted.toList(),
    'minScore': minScore,
  };

  factory Watchlist.fromJson(Map<String, Object?> j) {
    Set<String> s(String k) => {
      ...((j[k] as List?) ?? const []).cast<String>(),
    };
    return Watchlist(
      keywords: s('keywords'),
      packages: s('packages'),
      products: s('products'),
      cwes: s('cwes'),
      muted: s('muted'),
      minScore: (j['minScore'] as num?)?.toDouble() ?? 0,
    );
  }

  /// Parses comma/newline separated user input.
  static Set<String> parseList(String s) => {
    for (final p in s.split(RegExp(r'[,\n，]')))
      if (p.trim().isNotEmpty) p.trim().toLowerCase(),
  };
}

class Scored {
  const Scored(this.item, this.score, this.reasons);
  final SignalItem item;
  final double score;
  final List<String> reasons;
  bool get isNoise => score <= 0;
}

/// relevance × freshness. Relevance needs at least one watch match, a KEV
/// listing, or a critical score; everything else is noise (score 0).
Scored scoreItem(
  SignalItem it,
  Watchlist w,
  DateTime now, {
  Set<String> seen = const {},
}) {
  final hay = '${it.title} ${it.summary}'.toLowerCase();
  if (w.muted.any(hay.contains)) return Scored(it, 0, const ['muted']);

  final reasons = <String>[];
  var rel = 0.0;

  for (final p in w.packages) {
    final hit = p.contains('/')
        ? it.packages.contains(p)
        : it.packages.any((q) => q == p || q.endsWith('/$p'));
    if (hit) {
      rel += 3;
      reasons.add('pkg $p');
    }
  }
  for (final p in w.products) {
    if (it.products.any((q) => q.contains(p)) || hay.contains(p)) {
      rel += 2;
      reasons.add('product $p');
    }
  }
  for (final c in w.cwes) {
    if (it.cwes.map((e) => e.toLowerCase()).contains(c)) {
      rel += 1.5;
      reasons.add(c.toUpperCase());
    }
  }
  for (final k in w.keywords) {
    if (hay.contains(k)) {
      rel += 1.5;
      reasons.add('“$k”');
    }
  }
  final watched = rel > 0;

  if (it.kev) {
    rel += 3;
    reasons.add('KEV');
  } else if (it.exploited) {
    rel += 1.5;
    reasons.add('exploit');
  }
  final s = it.score;
  if (s != null) {
    if (s < w.minScore && !watched && !it.kev) {
      return Scored(it, 0, ['below ${w.minScore}']);
    }
    rel += s / 10 * 2;
    if (s >= 9) reasons.add('critical ${s.toStringAsFixed(1)}');
  }

  // Unwatched, non-KEV, non-critical: noise.
  if (!watched && !it.kev && (s ?? 0) < 9) return Scored(it, 0, reasons);

  // Freshness: half-life 3 days; seen items sink.
  final ageDays = it.published == null
      ? 1.0
      : math.max(0, now.difference(it.published!).inHours / 24.0);
  var fresh = math.pow(0.5, ageDays / 3).toDouble();
  if (seen.contains(it.id)) fresh *= 0.3;
  return Scored(it, rel * fresh, reasons);
}

List<Scored> rank(
  Iterable<SignalItem> items,
  Watchlist w,
  DateTime now, {
  Set<String> seen = const {},
  bool includeNoise = false,
}) {
  final s = [for (final i in items) scoreItem(i, w, now, seen: seen)];
  final kept = includeNoise ? s : s.where((x) => !x.isNoise).toList();
  kept.sort((a, b) => b.score.compareTo(a.score));
  return kept;
}
