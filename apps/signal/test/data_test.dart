import 'dart:io';

import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:signal/src/data/signal_repository.dart';
import 'package:signal/src/data/sources.dart';
import 'package:signal/src/data/study_repository.dart';
import 'package:signal/src/domain/scoring.dart';
import 'package:srs/srs.dart';

String fx(String n) => File('test/fixtures/$n').readAsStringSync();

void main() {
  final now = DateTime.utc(2026, 11, 29, 1);
  late DocumentStore store;
  final requests = <http.Request>[];

  final client = MockClient((req) async {
    requests.add(req);
    final u = req.url.toString();
    if (u.endsWith('reports/2026-11-29.json')) {
      return http.Response('not yet', 404);
    }
    if (u.endsWith('reports/2026-11-28.json')) {
      if (req.headers['Authorization'] != 'Bearer tok') {
        return http.Response('no', 401);
      }
      return http.Response(fx('sentinel.json'), 200);
    }
    if (u.contains('kev')) return http.Response(fx('kev.json'), 200);
    if (u.contains('rss')) {
      return http.Response.bytes(fx('rss.xml').codeUnits, 200);
    }
    return http.Response('boom', 500);
  });

  setUp(() {
    requests.clear();
    store = DocumentStore(NativeDatabase.memory());
  });
  tearDown(() => store.close());

  SignalRepository repo(TokenStore t) => SignalRepository(
    store: store,
    fetcher: SourceFetcher(client),
    tokens: t,
    clock: () => now,
  );

  test('refresh: sentinel date fallback + token, KEV, RSS, failing source reported', () async {
    final tokens = MemoryTokenStore();
    await tokens.write('ops', 'tok');
    final r = repo(tokens);
    await r.saveSources(const [
      SourceConfig(
        id: 'ops',
        kind: SourceKind.sentinel,
        label: 'ops',
        url: 'https://example.com/reports/{date}.json',
        needsToken: true,
      ),
      SourceConfig(
        id: 'kev',
        kind: SourceKind.kev,
        label: 'KEV',
        url: 'https://x/kev.json',
      ),
      SourceConfig(
        id: 'hn',
        kind: SourceKind.feed,
        label: 'HN',
        url: 'https://x/rss',
      ),
      SourceConfig(
        id: 'bad',
        kind: SourceKind.feed,
        label: 'Bad',
        url: 'https://x/bad',
      ),
      SourceConfig(
        id: 'off',
        kind: SourceKind.feed,
        label: 'Off',
        url: 'https://x/off',
        enabled: false,
      ),
    ]);
    final rep = await r.refresh();
    expect(rep.errors, ['Bad: HTTP 500']);
    // 2 sentinel + 1 recent KEV + 2 rss, one rss merges into the CVE.
    expect(rep.total, 4);
    expect(requests.map((q) => q.url.path), isNot(contains('/off')));
    final ranked = rank(
      await r.all(),
      const Watchlist(packages: {'lodash'}),
      now,
    );
    expect(ranked.first.item.id, 'CVE-2026-1111');
    expect(ranked.first.item.sources, contains('feed:HN'));

    // Idempotent: a second refresh does not duplicate.
    expect((await r.refresh()).total, 4);
  });

  test('watchlist, sources and seen persist', () async {
    final r = repo(MemoryTokenStore());
    expect((await r.sources()).map((s) => s.id), contains('kev'));
    await r.saveWatchlist(const Watchlist(keywords: {'rust'}));
    expect((await r.watchlist()).keywords, {'rust'});
    await r.markSeen('CVE-1');
    expect(await r.seen(), {'CVE-1'});
  });

  group('StudyRepository', () {
    var t = DateTime.utc(2026, 11, 29, 9);
    late StudyRepository study;
    late MemoryScheduler sched;

    setUp(() {
      t = DateTime.utc(2026, 11, 29, 9);
      sched = MemoryScheduler();
      study = StudyRepository(
        store: store,
        engine: SrsEngine(clock: () => t),
        scheduler: sched,
        quiet: QuietHours.none,
      );
    });

    test(
      'card from item is idempotent; review reschedules one grouped note',
      () async {
        final r = repo(MemoryTokenStore());
        await r.saveSources(const [
          SourceConfig(
            id: 'kev',
            kind: SourceKind.kev,
            label: 'KEV',
            url: 'https://x/kev.json',
          ),
        ]);
        await r.refresh();
        final item = (await r.all()).single;
        final c1 = await study.addFromItem(item);
        final c2 = await study.addFromItem(item);
        expect(c1.id, c2.id);
        expect(c1.back, contains('已被利用 (KEV)'));
        expect(await study.all(), hasLength(1));

        var c = await study.review(c1, Rating.good);
        t = t.add(const Duration(minutes: 11));
        c = await study.review(c, Rating.good);
        await study.addNote('What is SSRF?', 'Server-side request forgery');
        final n = await study.addNote('CWE-611?', 'XXE');
        t = t.add(const Duration(seconds: 1));
        await study.review(n, Rating.again); // due in ~1 min
        expect(sched.scheduled, isNotEmpty);
        expect(
          sched.scheduled.values.every((p) => p.key.startsWith('srs')),
          isTrue,
        );
      },
    );

    test('weak spots surface lapsed cards first in queue', () async {
      var a = await study.addNote('A', 'a');
      var b = await study.addNote('B', 'b');
      for (final step in [Rating.good, Rating.good]) {
        a = await study.review(a, step);
        b = await study.review(b, step);
        t = t.add(const Duration(minutes: 11));
      }
      t = t.add(const Duration(days: 10));
      a = await study.review(a, Rating.again);
      a = await study.review(a, Rating.good);
      t = t.add(const Duration(days: 30));
      final q = study.engine.queue(await study.all());
      expect(q.first.id, a.id);
      expect(a.lapses, 1);
    });
  });
}
