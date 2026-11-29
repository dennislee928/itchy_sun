import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/parsers.dart';
import '../domain/signal_item.dart';

enum SourceKind { sentinel, kev, feed }

/// A user-configured intel source. Secrets never live here; see [TokenStore].
class SourceConfig {
  const SourceConfig({
    required this.id,
    required this.kind,
    required this.label,
    required this.url,
    this.enabled = true,
    this.needsToken = false,
  });

  final String id;
  final SourceKind kind;
  final String label;

  /// For `sentinel`, may contain `{date}` (UTC yyyy-MM-dd), e.g.
  /// `https://raw.githubusercontent.com/<you>/<ops>/main/reports/{date}.json`.
  final String url;
  final bool enabled;

  /// Send `Authorization: Bearer <token>` (private ops repo).
  final bool needsToken;

  SourceConfig copyWith({bool? enabled}) => SourceConfig(
    id: id,
    kind: kind,
    label: label,
    url: url,
    enabled: enabled ?? this.enabled,
    needsToken: needsToken,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'label': label,
    'url': url,
    'enabled': enabled,
    'needsToken': needsToken,
  };

  factory SourceConfig.fromJson(Map<String, Object?> j) => SourceConfig(
    id: j['id']! as String,
    kind: SourceKind.values.byName(j['kind']! as String),
    label: j['label']! as String,
    url: j['url']! as String,
    enabled: (j['enabled'] as bool?) ?? true,
    needsToken: (j['needsToken'] as bool?) ?? false,
  );
}

/// Keyless public defaults. NVD is deliberately absent: its API key is
/// tied to the requester and must not ship in a client; vuln-sentinel
/// collects NVD server-side instead.
const defaultSources = [
  SourceConfig(
    id: 'kev',
    kind: SourceKind.kev,
    label: 'CISA KEV',
    url: 'https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json',
  ),
  SourceConfig(
    id: 'gh-security-blog',
    kind: SourceKind.feed,
    label: 'GitHub Security Blog',
    url: 'https://github.blog/security/feed/',
  ),
  SourceConfig(
    id: 'flutter-releases',
    kind: SourceKind.feed,
    label: 'Flutter releases',
    url: 'https://github.com/flutter/flutter/releases.atom',
    enabled: false,
  ),
];

abstract interface class TokenStore {
  Future<String?> read(String sourceId);
  Future<void> write(String sourceId, String? token);
}

class MemoryTokenStore implements TokenStore {
  final _m = <String, String>{};
  @override
  Future<String?> read(String sourceId) async => _m[sourceId];
  @override
  Future<void> write(String sourceId, String? token) async =>
      token == null ? _m.remove(sourceId) : _m[sourceId] = token;
}

class SourceFetcher {
  SourceFetcher(this._client, {this.kevWindow = const Duration(days: 30)});

  final http.Client _client;
  final Duration kevWindow;

  Future<List<SignalItem>> fetch(
    SourceConfig s, {
    required DateTime now,
    String? token,
  }) async {
    final urls = s.kind == SourceKind.sentinel && s.url.contains('{date}')
        // Today's report may not exist yet: fall back to yesterday.
        ? [
            _dated(s.url, now),
            _dated(s.url, now.subtract(const Duration(days: 1))),
          ]
        : [s.url];
    http.Response? res;
    for (final u in urls) {
      res = await _client.get(
        Uri.parse(u),
        headers: {
          'Accept': 'application/json, application/xml;q=0.9, */*;q=0.8',
          if (s.needsToken && token != null) 'Authorization': 'Bearer $token',
          // GitHub raw for private repos needs the raw media type via API URLs.
          if (u.contains('api.github.com'))
            'Accept': 'application/vnd.github.raw+json',
        },
      );
      if (res.statusCode == 200) break;
    }
    if (res == null || res.statusCode != 200) {
      throw SourceError(s.label, 'HTTP ${res?.statusCode}');
    }
    final body = utf8.decode(res.bodyBytes);
    return switch (s.kind) {
      SourceKind.sentinel => parseSentinel(
        jsonDecode(body) as Map<String, Object?>,
      ),
      SourceKind.kev => parseKev(
        jsonDecode(body) as Map<String, Object?>,
        since: now.subtract(kevWindow),
      ),
      SourceKind.feed => parseFeed(body, label: s.label),
    };
  }

  static String _dated(String url, DateTime t) {
    final u = t.toUtc();
    final d =
        '${u.year}-${u.month.toString().padLeft(2, '0')}-${u.day.toString().padLeft(2, '0')}';
    return url.replaceAll('{date}', d);
  }
}

class SourceError implements Exception {
  SourceError(this.source, this.reason);
  final String source;
  final String reason;
  @override
  String toString() => '$source: $reason';
}
