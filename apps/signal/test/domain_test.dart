import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:signal/src/domain/parsers.dart';
import 'package:signal/src/domain/scoring.dart';
import 'package:signal/src/domain/signal_item.dart';

String fx(String n) => File('test/fixtures/$n').readAsStringSync();
Map<String, Object?> fj(String n) => jsonDecode(fx(n)) as Map<String, Object?>;

void main() {
  final now = DateTime.utc(2026, 11, 29, 1);

  group('parsers', () {
    test('sentinel', () {
      final items = parseSentinel(fj('sentinel.json'));
      expect(items, hasLength(2));
      final a = items.first;
      expect(a.packages, {'npm/lodash'});
      expect(a.aliases, {'GHSA-39mw-5chv-jh47'});
      expect(a.sources, containsAll(['sentinel', 'sentinel:nvd']));
      expect(a.score, 8.1);
    });

    test('kev keeps recent entries only', () {
      final items = parseKev(fj('kev.json'), since: DateTime.utc(2026, 11, 1));
      expect(items.map((e) => e.id), ['CVE-2026-120705']);
      expect(items.single.kev, isTrue);
      expect(items.single.products, contains('osgeo geoserver'));
      expect(items.single.cwes, contains('CWE-611'));
    });

    test('rss: html stripped, url normalised, ids extracted, rfc822 date', () {
      final items = parseFeed(fx('rss.xml'), label: 'HN');
      expect(items, hasLength(2));
      final p = items.first;
      expect(p.id, 'https://example.com/post/1');
      expect(p.aliases, {'GHSA-39mw-5chv-jh47'});
      expect(p.summary, 'PoC for lodash merge');
      expect(p.published, DateTime.utc(2026, 11, 28, 12));
      expect(items.last.published, DateTime.utc(2026, 11, 28, 12));
    });

    test('atom (GitHub releases)', () {
      final items = parseFeed(fx('releases.atom'), label: 'flutter');
      expect(items.single.title, '3.48.0');
      expect(
        items.single.url,
        'https://github.com/flutter/flutter/releases/tag/3.48.0',
      );
      expect(items.single.summary, contains('material.dart'));
      expect(items.single.published, DateTime.utc(2026, 11, 27, 18));
    });
  });

  group('dedupe', () {
    test('merges advisory and blog post sharing a GHSA alias', () {
      final s = parseSentinel(fj('sentinel.json'));
      final rss = parseFeed(fx('rss.xml'), label: 'HN');
      final merged = dedupe([
        ...s,
        ...rss,
      ]);
      expect(merged, hasLength(3));
      final m = merged.firstWhere((e) => e.id == 'CVE-2026-1111');
      expect(m.sources, containsAll(['sentinel', 'feed:HN']));
      expect(m.allIds, contains('https://example.com/post/1'));
    });

    test('normalizeUrl', () {
      expect(
        normalizeUrl('http://WWW.Example.com/a/?utm_medium=x&id=3#frag'),
        'https://example.com/a?id=3',
      );
    });

    test('json round-trip', () {
      final k = parseKev(fj('kev.json')).first;
      expect(SignalItem.fromJson(k.toJson()).toJson(), k.toJson());
    });
  });

  group('scoring', () {
    final items = [
      ...parseSentinel(fj('sentinel.json')),
      ...parseKev(fj('kev.json'), since: DateTime.utc(2026, 11, 1)),
      ...parseFeed(fx('rss.xml'), label: 'HN'),
    ];

    test('watched package ranks first; unwatched low score is noise', () {
      const w = Watchlist(packages: {'lodash'});
      final r = rank(items, w, now);
      expect(r.first.item.id, 'CVE-2026-1111');
      expect(r.first.reasons, contains('pkg lodash'));
      expect(r.map((e) => e.item.id), isNot(contains('CVE-2026-2222')));
      expect(
        r.map((e) => e.item.id),
        contains('CVE-2026-120705'),
      ); // KEV always surfaces
      expect(
        r.map((e) => e.item.title),
        isNot(contains('Show HN: my weekend project')),
      );
    });

    test('muted terms drop items', () {
      const w = Watchlist(products: {'geoserver'}, muted: {'geoserver'});
      expect(scoreItem(items[2], w, now).isNoise, isTrue);
    });

    test('freshness decays and seen items sink', () {
      const w = Watchlist(keywords: {'lodash'});
      final a = items.first;
      final fresh = scoreItem(a, w, now).score;
      final old = scoreItem(a, w, now.add(const Duration(days: 6))).score;
      final seen = scoreItem(a, w, now, seen: {a.id}).score;
      expect(old, closeTo(fresh / 4, 0.01));
      expect(seen, lessThan(fresh));
    });

    test('watchlist json + parseList', () {
      final w = Watchlist(
        keywords: Watchlist.parseList('Rust, kubernetes，\n  openssl'),
      );
      expect(w.keywords, {'rust', 'kubernetes', 'openssl'});
      expect(Watchlist.fromJson(w.toJson()).keywords, w.keywords);
    });
  });
}
