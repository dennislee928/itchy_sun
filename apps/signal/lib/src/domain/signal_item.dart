/// One piece of incoming intel (advisory, release, article), normalised
/// across sources.
class SignalItem {
  SignalItem({
    required this.id,
    required this.title,
    required this.source,
    this.aliases = const {},
    this.summary = '',
    this.url,
    this.published,
    this.score,
    this.cwes = const {},
    this.packages = const {},
    this.products = const {},
    this.kev = false,
    this.exploited = false,
    Set<String>? sources,
  }) : sources = sources ?? {source};

  /// Canonical id: CVE/GHSA id for advisories, normalised URL otherwise.
  final String id;
  final Set<String> aliases;
  final String title;
  final String summary;
  final String? url;
  final DateTime? published;

  /// Primary source label ("kev", "sentinel", "rss:Hacker News").
  final String source;
  final Set<String> sources;

  /// CVSS-like 0–10, when known.
  final double? score;
  final Set<String> cwes;

  /// `ecosystem/name` or bare `name`, lower-cased.
  final Set<String> packages;

  /// "vendor product", lower-cased.
  final Set<String> products;

  /// Listed in CISA Known Exploited Vulnerabilities.
  final bool kev;

  /// Public exploit reference known.
  final bool exploited;

  Set<String> get allIds => {id, ...aliases};

  SignalItem merge(SignalItem o) {
    final better = (o.score ?? -1) > (score ?? -1);
    return SignalItem(
      id: _preferId(id, o.id),
      aliases: {...allIds, ...o.allIds}..remove(_preferId(id, o.id)),
      title: title.isNotEmpty ? title : o.title,
      summary: summary.length >= o.summary.length ? summary : o.summary,
      url: url ?? o.url,
      published: _min(published, o.published),
      source: source,
      sources: {...sources, ...o.sources},
      score: better ? o.score : score,
      cwes: {...cwes, ...o.cwes},
      packages: {...packages, ...o.packages},
      products: {...products, ...o.products},
      kev: kev || o.kev,
      exploited: exploited || o.exploited,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'aliases': aliases.toList(),
    'title': title,
    'summary': summary,
    'url': url,
    'published': published?.toIso8601String(),
    'source': source,
    'sources': sources.toList(),
    'score': score,
    'cwes': cwes.toList(),
    'packages': packages.toList(),
    'products': products.toList(),
    'kev': kev,
    'exploited': exploited,
  };

  factory SignalItem.fromJson(Map<String, Object?> j) {
    Set<String> s(String k) => {
      ...((j[k] as List?) ?? const []).cast<String>(),
    };
    return SignalItem(
      id: j['id']! as String,
      aliases: s('aliases'),
      title: j['title']! as String,
      summary: (j['summary'] as String?) ?? '',
      url: j['url'] as String?,
      published: j['published'] == null
          ? null
          : DateTime.parse(j['published']! as String),
      source: j['source']! as String,
      sources: s('sources'),
      score: (j['score'] as num?)?.toDouble(),
      cwes: s('cwes'),
      packages: s('packages'),
      products: s('products'),
      kev: (j['kev'] as bool?) ?? false,
      exploited: (j['exploited'] as bool?) ?? false,
    );
  }

  static DateTime? _min(DateTime? a, DateTime? b) =>
      a == null ? b : (b == null ? a : (a.isBefore(b) ? a : b));

  static int _rank(String id) => id.startsWith('CVE-')
      ? 0
      : id.startsWith('GHSA-')
      ? 1
      : id.startsWith('http')
      ? 5
      : 2;

  static String _preferId(String a, String b) => _rank(a) <= _rank(b) ? a : b;
}

/// Merges items that share any id/alias (CVE ↔ GHSA ↔ URL).
List<SignalItem> dedupe(Iterable<SignalItem> items) {
  final out = <SignalItem>[];
  final index = <String, int>{};
  for (final it in items) {
    final hit = it.allIds.map((i) => index[i]).whereType<int>().firstOrNull;
    if (hit == null) {
      out.add(it);
      for (final i in it.allIds) {
        index[i] = out.length - 1;
      }
    } else {
      out[hit] = out[hit].merge(it);
      for (final i in out[hit].allIds) {
        index[i] = hit;
      }
    }
  }
  return out;
}

/// Canonical advisory id: `CVE-2026-1` upper-case, `GHSA-xxxx-xxxx-xxxx`
/// with a lower-case body (GitHub's form). Other ids are returned trimmed.
String canonicalId(String id) {
  final t = id.trim();
  final u = t.toUpperCase();
  if (u.startsWith('CVE-')) return u;
  if (u.startsWith('GHSA-')) return 'GHSA-${t.substring(5).toLowerCase()}';
  return t;
}

/// Lower-cases, drops scheme/`www.`/fragment/tracking params and trailing `/`.
String normalizeUrl(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || u.host.isEmpty) return url.trim();
  final qp = Map.of(
    u.queryParameters,
  )..removeWhere((k, _) => k.startsWith('utm_') || k == 'ref' || k == 'fbclid');
  final host = u.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  var path = u.path.endsWith('/')
      ? u.path.substring(0, u.path.length - 1)
      : u.path;
  if (path.isEmpty) path = '';
  final q = qp.isEmpty ? '' : '?${Uri(queryParameters: qp).query}';
  return 'https://$host$path$q';
}
