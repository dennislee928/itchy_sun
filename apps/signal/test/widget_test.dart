import 'dart:io';

import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:signal/src/app.dart';
import 'package:signal/src/data/sources.dart';
import 'package:signal/src/domain/scoring.dart';
import 'package:signal/src/providers.dart';

void main() {
  final now = DateTime(2026, 11, 29, 9);
  final kev = File('test/fixtures/kev.json').readAsStringSync();
  final sentinel = File('test/fixtures/sentinel.json').readAsStringSync();
  late DocumentStore store;

  setUp(() => store = DocumentStore(NativeDatabase.memory()));

  Widget app() => ProviderScope(
    overrides: [
      storeProvider.overrideWithValue(store),
      schedulerProvider.overrideWithValue(MemoryScheduler()),
      clockProvider.overrideWithValue(() => now),
      httpProvider.overrideWithValue(
        MockClient(
          (r) async =>
              http.Response(r.url.path.contains('kev') ? kev : sentinel, 200),
        ),
      ),
    ],
    child: const SignalApp(),
  );

  Future<void> seed(WidgetTester tester) async {
    final c = ProviderContainer(
      overrides: [
        storeProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => now),
        httpProvider.overrideWithValue(
          MockClient(
            (r) async =>
                http.Response(r.url.path.contains('kev') ? kev : sentinel, 200),
          ),
        ),
      ],
    );
    final repo = c.read(signalRepoProvider);
    await tester.runAsync(() async {
      await repo.saveSources(const [
        SourceConfig(
          id: 'kev',
          kind: SourceKind.kev,
          label: 'KEV',
          url: 'https://x/kev.json',
        ),
        SourceConfig(
          id: 'ops',
          kind: SourceKind.sentinel,
          label: 'ops',
          url: 'https://x/ops.json',
        ),
      ]);
      await repo.saveWatchlist(const Watchlist(packages: {'lodash'}));
      await repo.refresh();
    });
    c.dispose();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('feed ranks watched advisory first and hides noise', (
    tester,
  ) async {
    await seed(tester);
    await tester.pumpWidget(app());
    await settle(tester);
    expect(find.text('訊號 2 / 3'), findsOneWidget);
    expect(find.text('lodash prototype pollution in merge'), findsOneWidget);
    expect(find.text('Obscure printer firmware bug'), findsNothing);
    await tester.tap(find.byTooltip('顯示雜訊'));
    await tester.pumpAndSettle();
    expect(find.text('Obscure printer firmware bug'), findsOneWidget);
  });

  testWidgets('learn → review → rate', (tester) async {
    await seed(tester);
    await tester.pumpWidget(app());
    await settle(tester);
    await tester.tap(find.text('lodash prototype pollution in merge'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('learn-CVE-2026-1111')));
    await settle(tester);
    await tester.pump(const Duration(seconds: 5)); // let the SnackBar go
    await tester.pumpAndSettle();
    await tester.tap(find.text('複習').last);
    await settle(tester);
    expect(find.text('複習 1'), findsOneWidget);
    await tester.tap(find.text('顯示答案'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      contains('npm/lodash'),
    );
    await tester.tap(find.text('記得'));
    await settle(tester);
    // Learning step (10 min) → no longer due now.
    expect(find.text('複習 0'), findsOneWidget);
  });

  testWidgets('settings saves watchlist', (tester) async {
    await tester.pumpWidget(app());
    await settle(tester);
    await tester.tap(find.text('設定'));
    await settle(tester);
    await tester.enterText(
      find.byKey(const Key('wl-keywords')),
      'RCE, kubernetes',
    );
    await tester.tap(find.byKey(const Key('save-watchlist')));
    await settle(tester);
    final c = ProviderContainer(
      overrides: [storeProvider.overrideWithValue(store)],
    );
    final w = await tester.runAsync(
      () => c.read(signalRepoProvider).watchlist(),
    );
    expect(w!.keywords, {'rce', 'kubernetes'});
    c.dispose();
  });
}
