import 'package:xml/xml.dart';

import 'signal_item.dart';

final _cveRe = RegExp(r'\b(CVE-\d{4}-\d{4,})\b', caseSensitive: false);
final _ghsaRe = RegExp(
  r'\b(GHSA(?:-[23456789cfghjmpqrvwx]{4}){3})\b',
  caseSensitive: false,
);

/// vuln-sentinel `reports/<date>.json` (`{since, until, feeds, advisories}`).
List<SignalItem> parseSentinel(Map<String, Object?> json) {
  final advisories = (json['advisories'] as List?) ?? const [];
  return [
    for (final raw in advisories.cast<Map<String, Object?>>())
      SignalItem(
        id: canonicalId(raw['id']! as String),
        aliases: {
          ...((raw['aliases'] as List?) ?? const []).cast<String>().map(
            canonicalId,
          ),
        },
        title: (raw['title'] as String?) ?? '',
        url: raw['url'] as String?,
        published: raw['published'] == null
            ? null
            : DateTime.tryParse(raw['published']! as String),
        source: 'sentinel',
        sources: {
          'sentinel',
          ...((raw['sources'] as List?) ?? const []).cast<String>().map(
            (s) => 'sentinel:$s',
          ),
        },
        score: (raw['score'] as num?)?.toDouble(),
        cwes: {...((raw['cwes'] as List?) ?? const []).cast<String>()},
        packages: {
          for (final p
              in ((raw['packages'] as List?) ?? const [])
                  .cast<Map<String, Object?>>())
            '${(p['ecosystem']! as String).toLowerCase()}/${(p['name']! as String).toLowerCase()}',
        },
        exploited: ((raw['exploits'] as List?) ?? const []).isNotEmpty,
      ),
  ];
}

/// CISA KEV catalog. Keeps entries added on/after [since] (the full catalog
/// is ~2 MB and mostly old news).
List<SignalItem> parseKev(Map<String, Object?> json, {DateTime? since}) {
  final vulns = ((json['vulnerabilities'] as List?) ?? const [])
      .cast<Map<String, Object?>>();
  final out = <SignalItem>[];
  for (final v in vulns) {
    final added = DateTime.tryParse((v['dateAdded'] as String?) ?? '');
    if (since != null && added != null && added.isBefore(since)) continue;
    final vendor = ((v['vendorProject'] as String?) ?? '').toLowerCase();
    final product = ((v['product'] as String?) ?? '').toLowerCase();
    final id = canonicalId(v['cveID']! as String);
    out.add(
      SignalItem(
        id: id,
        title: (v['vulnerabilityName'] as String?) ?? id,
        summary: (v['shortDescription'] as String?) ?? '',
        url: 'https://nvd.nist.gov/vuln/detail/$id',
        published: added,
        source: 'kev',
        cwes: {...((v['cwes'] as List?) ?? const []).cast<String>()},
        products: {
          if (product.isNotEmpty) '$vendor $product'.trim(),
          if (product.isNotEmpty) product,
        },
        kev: true,
        exploited: true,
      ),
    );
  }
  return out;
}

/// RSS 2.0 or Atom (incl. GitHub `releases.atom`). [label] names the feed.
List<SignalItem> parseFeed(String xmlText, {required String label}) {
  final doc = XmlDocument.parse(xmlText);
  final root = doc.rootElement;
  final atom = root.name.local == 'feed';
  final entries = atom
      ? root.findElements('entry')
      : root.findAllElements('item');
  final out = <SignalItem>[];
  for (final e in entries) {
    String? text(String name) => e.getElement(name)?.innerText.trim();
    final title = _stripHtml(text('title') ?? '');
    String? link;
    if (atom) {
      final links = e.findElements('link');
      link =
          (links
                      .where(
                        (l) =>
                            (l.getAttribute('rel') ?? 'alternate') ==
                            'alternate',
                      )
                      .firstOrNull ??
                  links.firstOrNull)
              ?.getAttribute('href');
    } else {
      link = text('link');
    }
    final body = _stripHtml(
      text(atom ? 'summary' : 'description') ?? text('content') ?? '',
    );
    final date = _parseDate(
      text(atom ? 'updated' : 'pubDate') ?? text('published') ?? text('date'),
    );
    final ids = <String>{
      for (final m in _cveRe.allMatches('$title $body'))
        canonicalId(m.group(1)!),
      for (final m in _ghsaRe.allMatches('$title $body'))
        canonicalId(m.group(1)!),
    };
    final urlId = link == null ? null : normalizeUrl(link);
    final id = urlId ?? text(atom ? 'id' : 'guid') ?? '$label:$title';
    out.add(
      SignalItem(
        id: id,
        // A post about a CVE merges with the advisory itself.
        aliases: ids,
        title: title,
        summary: body.length > 600 ? '${body.substring(0, 600)}…' : body,
        url: link,
        published: date,
        source: 'feed:$label',
      ),
    );
  }
  return out;
}

String _stripHtml(String s) => s
    .replaceAll(RegExp(r'<[^>]+>'), ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

/// ISO-8601 or RFC-822 ("Sun, 29 Nov 2026 07:00:00 GMT" / "+0800").
DateTime? _parseDate(String? s) {
  if (s == null || s.isEmpty) return null;
  final iso = DateTime.tryParse(s);
  if (iso != null) return iso.toUtc();
  final m = RegExp(
    r'(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4}|[A-Z]{1,4})?',
  ).firstMatch(s);
  if (m == null) return null;
  final month = _months[m.group(2)!.toLowerCase()];
  if (month == null) return null;
  var t = DateTime.utc(
    int.parse(m.group(3)!),
    month,
    int.parse(m.group(1)!),
    int.parse(m.group(4)!),
    int.parse(m.group(5)!),
    int.tryParse(m.group(6) ?? '') ?? 0,
  );
  final tz = m.group(7);
  if (tz != null && (tz.startsWith('+') || tz.startsWith('-'))) {
    final sign = tz.startsWith('-') ? -1 : 1;
    final off = Duration(
      hours: int.parse(tz.substring(1, 3)),
      minutes: int.parse(tz.substring(3, 5)),
    );
    t = sign > 0 ? t.subtract(off) : t.add(off);
  }
  return t;
}
