import 'dart:convert';
import 'dart:io';

import 'package:core_storage/core_storage.dart';
import 'package:crowd/src/data/crowd_repository.dart';
import 'package:crowd/src/domain/commute.dart';
import 'package:crowd/src/domain/decision.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final shilin = File('test/fixtures/shilin.html').readAsStringSync();
  final eta = File('test/fixtures/bus_eta.json').readAsStringSync();
  var now = DateTime(2026, 11, 29, 16, 5);
  late DocumentStore store;
  final hits = <String>[];

  final client = MockClient((r) async {
    hits.add('${r.method} ${r.url}');
    final u = r.url.toString();
    if (u == 'https://www.slsc-taipei.org/') {
      return http.Response.bytes(utf8.encode(shilin), 200);
    }
    if (u.contains('tpejjsports')) return http.Response('down', 503);
    if (u == 'https://proxy.test/venues') {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'at': 0,
            'venues': [
              {
                'id': 'tpe-shilin',
                'name': '士林運動中心',
                'scrapable': true,
                'live': {
                  'at': now.millisecondsSinceEpoch,
                  'areas': [
                    {'area': '健身房', 'count': 90, 'capacity': 100},
                  ],
                },
                'reports': {'ratio': 0.8, 'n': 3},
                'forecast': {
                  '健身房': [0.9, 0.8, 0.5, 0.3, null],
                },
              },
              {
                'id': 'tpe-daan',
                'name': '大安',
                'scrapable': false,
                'live': null,
                'reports': null,
                'forecast': {},
              },
              {
                'id': 'unknown',
                'name': 'x',
                'scrapable': true,
                'live': null,
                'reports': null,
                'forecast': {},
              },
            ],
          }),
        ),
        200,
      );
    }
    if (u.startsWith(
      'https://proxy.test/tdx/v2/Bus/EstimatedTimeOfArrival/City/Taipei/620',
    )) {
      return http.Response.bytes(utf8.encode(eta), 200);
    }
    if (u == 'https://proxy.test/reports') {
      return http.Response('{"ok":true}', 201);
    }
    return http.Response('nope', 404);
  });

  setUp(() {
    hits.clear();
    now = DateTime(2026, 11, 29, 16, 5);
    store = DocumentStore(NativeDatabase.memory());
  });
  tearDown(() => store.close());

  CrowdRepository repo() =>
      CrowdRepository(store: store, client: client, clock: () => now);

  test('direct mode: scrapes server-rendered venues, skips JS shells, samples baseline', () async {
    final r = repo();
    final s = await r.snapshots();
    final shilinSnap = s.firstWhere((x) => x.venue.id == 'tpe-shilin');
    expect(shilinSnap.source, DataSource.direct);
    expect(shilinSnap.area('健身房')!.count, 55);
    expect(
      s.firstWhere((x) => x.venue.id == 'tpe-daan').source,
      DataSource.none,
    );
    expect(
      s.firstWhere((x) => x.venue.id == 'tpe-zhongzheng').source,
      DataSource.none,
    );
    expect(
      hits.where((h) => h.contains('daansports')),
      isEmpty,
      reason: 'JS-gated venue is not fetched',
    );

    // The sample becomes a local forecast for the current hour.
    final again = await r.snapshots();
    expect(
      again.firstWhere((x) => x.venue.id == 'tpe-shilin').forecast['健身房']![0],
      closeTo(0.55, 1e-9),
    );

    // Rate-limited sampling: a second sample within 10 min is ignored.
    final b1 = (await store.get(
      CrowdRepository.baselines,
      'tpe-shilin',
    ))!.data['last'];
    now = now.add(const Duration(minutes: 3));
    await r.snapshots();
    expect(
      (await store.get(CrowdRepository.baselines, 'tpe-shilin'))!.data['last'],
      b1,
    );
  });

  test(
    'proxy mode: live + forecast + reports; bus ETA feeds the decision',
    () async {
      final r = repo();
      await r.setProxyUrl('https://proxy.test/');
      expect(await r.proxyUrl(), 'https://proxy.test');
      final s = await r.snapshots();
      expect(s.map((x) => x.venue.id), ['tpe-shilin', 'tpe-daan']);
      final sh = s.first;
      expect(sh.source, DataSource.proxy);
      expect(sh.reportCount, 3);
      expect(s[1].liveRatio('健身房'), isNull);

      const trip = Trip(
        id: 't1',
        name: '家→士林',
        venueId: 'tpe-shilin',
        walkMinutes: 5,
        busCity: 'Taipei',
        busRoute: '620',
        busStop: '士林運動中心',
        busDirection: 0,
        rideMinutes: 15,
      );
      final st = await r.status(trip, sh);
      expect(st.busWaitSeconds, 180);
      expect(st.commuteMinutes, 5 + 15 + 3);
      expect(st.decision.verdict, Verdict.wait);
      expect(await r.report('tpe-shilin', 'busy'), isTrue);
    },
  );

  test('proxy down → falls back to direct', () async {
    final r = repo();
    await r.setProxyUrl('https://dead.test');
    final s = await r.snapshots();
    expect(
      s.firstWhere((x) => x.venue.id == 'tpe-shilin').source,
      DataSource.direct,
    );
    expect(await r.report('tpe-shilin', 'ok'), isFalse);
  });

  test('trips persist', () async {
    final r = repo();
    await r.saveTrip(const Trip(id: 'a', name: 'A', venueId: 'tpe-shilin'));
    expect((await r.listTrips()).single.name, 'A');
    await r.deleteTrip(const Trip(id: 'a', name: 'A', venueId: 'tpe-shilin'));
    expect(await r.listTrips(), isEmpty);
  });
}
