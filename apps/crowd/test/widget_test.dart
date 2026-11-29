import 'dart:convert';
import 'dart:io';

import 'package:core_storage/core_storage.dart';
import 'package:crowd/src/app.dart';
import 'package:crowd/src/data/crowd_repository.dart';
import 'package:crowd/src/domain/commute.dart';
import 'package:crowd/src/domain/gym.dart';
import 'package:crowd/src/providers.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final shilin = File('test/fixtures/shilin.html').readAsStringSync();
  final now = DateTime(2026, 11, 29, 16, 5);
  late DocumentStore store;
  final client = MockClient(
    (r) async => r.url.host.contains('slsc')
        ? http.Response.bytes(utf8.encode(shilin), 200)
        : http.Response('x', 503),
  );

  setUp(() => store = DocumentStore(NativeDatabase.memory()));

  Widget app() => ProviderScope(
    overrides: [
      storeProvider.overrideWithValue(store),
      httpProvider.overrideWithValue(client),
      clockProvider.overrideWithValue(() => now),
    ],
    child: const CrowdApp(),
  );

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 3; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
    }
  }

  testWidgets('trip with quiet gym → go now', (tester) async {
    await tester.runAsync(
      () => CrowdRepository(store: store, client: client).saveTrip(
        const Trip(
          id: 't',
          name: '家 → 士林',
          venueId: 'tpe-shilin',
          walkMinutes: 10,
        ),
      ),
    );
    await tester.pumpWidget(app());
    await settle(tester);
    await tester.tap(find.text('行程'));
    await settle(tester);
    expect(find.text('家 → 士林'), findsOneWidget);
    // 55% now with no history → live value carried 30 min, below 60% threshold.
    expect(
      tester.widget<Text>(find.byKey(const Key('verdict-t'))).data,
      '現在出發',
    );
  });

  testWidgets('venues tab shows live counts and JS-gated hint', (tester) async {
    await tester.pumpWidget(app());
    await settle(tester);
    await tester.tap(find.text('場館'));
    await settle(tester);
    expect(find.byKey(const Key('area-tpe-shilin-健身房')), findsOneWidget);
    expect(find.text('健身房 55 / 100（55%）'), findsOneWidget);
    expect(find.text('官網以 JS 顯示，需群眾回報'), findsOneWidget);
  });

  group('nearby', () {
    final places = File('test/fixtures/places_gym.json').readAsStringSync();
    final placesClient = MockClient((r) async {
      if (r.url.host == 'places.googleapis.com') {
        return http.Response.bytes(utf8.encode(places), 200);
      }
      return client
          .send(http.Request(r.method, r.url))
          .then(http.Response.fromStream);
    });

    Widget nearbyApp() => ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(store),
        httpProvider.overrideWithValue(placesClient),
        clockProvider.overrideWithValue(() => now),
        locationProvider.overrideWith(
          (ref) async => const LatLng(25.0880, 121.5210),
        ),
      ],
      child: const CrowdApp(),
    );

    testWidgets('without a key, asks for one', (tester) async {
      await tester.pumpWidget(nearbyApp());
      await settle(tester);
      expect(find.text('前往設定'), findsOneWidget);
    });

    testWidgets('lists gyms with live, estimated and closed crowd', (
      tester,
    ) async {
      await tester.runAsync(
        () => CrowdRepository(store: store, client: client).setPlacesKey('k'),
      );
      await tester.pumpWidget(nearbyApp());
      await settle(tester);
      String people(String id) =>
          tester.widget<Text>(find.byKey(Key('people-$id'))).data!;
      // Shilin sports centre matches the scraped live count (55/100).
      expect(people('ChIJshilinSportsCenter01'), '55 人');
      expect(people('ChIJprivateGymXyz00002'), startsWith('約 '));
      expect(people('ChIJclosedStudio000003'), '—');

      await tester.tap(find.byKey(const Key('filter-private')));
      await tester.pump();
      expect(
        find.byKey(const Key('gym-ChIJshilinSportsCenter01')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('gym-ChIJprivateGymXyz00002')),
        findsOneWidget,
      );
    });
  });
}
