import 'dart:convert';
import 'dart:io';

import 'package:core_storage/core_storage.dart';
import 'package:crowd/src/app.dart';
import 'package:crowd/src/data/crowd_repository.dart';
import 'package:crowd/src/domain/commute.dart';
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
}
