import 'dart:convert';

import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:native_bridge/native_bridge.dart';
import 'package:sleep/src/app.dart';
import 'package:sleep/src/data/health_gateway.dart';
import 'package:sleep/src/data/repositories.dart';
import 'package:sleep/src/domain/sleep.dart';
import 'package:sleep/src/providers.dart';

DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);

void main() {
  // Sunday 29 Nov 21:00 → nights 28 (last night) … 15.
  final now = t(29, 21);
  late DocumentStore store;

  final health = FakeHealthGateway(
    segments: [
      // 27th: Garmin recorded normally.
      Segment(
        t(27, 23),
        t(28, 7),
        Stage.asleep,
        SourceKind.garmin,
        sourceName: 'Connect',
      ),
      // 28th: Garmin missed; only steps.
    ],
    stepSamples: [
      StepSample(t(28, 21), t(28, 23, 30), 800),
      StepSample(t(29, 6, 45), t(29, 7, 30), 600),
    ],
  );

  final ha = MockClient((r) async {
    if (r.headers['Authorization'] != 'Bearer tok') {
      return http.Response('no', 401);
    }
    return http.Response.bytes(
      utf8.encode(
        jsonEncode([
          {
            'entity_id': 'sensor.garmin_watch_battery_level',
            'state': '18',
            'attributes': {
              'device_class': 'battery',
              'friendly_name': 'Garmin Watch Battery Level',
            },
          },
          {
            'entity_id': 'sensor.earbuds_battery',
            'state': '90',
            'attributes': {
              'device_class': 'battery',
              'friendly_name': 'Earbuds Battery',
            },
          },
        ]),
      ),
      200,
    );
  });

  setUp(() => store = DocumentStore(NativeDatabase.memory()));
  tearDown(() => store.close());

  test(
    'nights: Garmin night, missed night backfilled from steps, manual override',
    () async {
      final repo = SleepRepository(
        store: store,
        health: health,
        clock: () => now,
      );
      var nights = await repo.nights(count: 3);
      expect(nights.map((n) => n.night.day), [28, 27, 26]);
      final last = nights.first;
      expect(last.primary, SourceKind.stepsGap);
      expect(last.garminMissing, isTrue);
      expect(last.bedtime, t(28, 23, 45));
      expect(nights[1].primary, SourceKind.garmin);
      expect(nights[1].garminMissing, isFalse);

      await repo.addManual(t(28, 23, 10), t(29, 6, 50));
      nights = await repo.nights(count: 3);
      expect(nights.first.primary, SourceKind.manual);
      expect(nights.first.asleep, const Duration(hours: 7, minutes: 40));
    },
  );

  test('devices: phone + HA, token from secret store, bedtime notes', () async {
    final secrets = MemorySecretStore();
    final sched = MemoryScheduler();
    final repo = StatusRepository(
      store: store,
      client: ha,
      secrets: secrets,
      battery: FakeBatterySource(level: 25),
      scheduler: sched,
      clock: () => now,
    );
    expect((await repo.devices()).devices.map((d) => d.id), ['phone']);
    await repo.saveSettings(
      const StatusSettings(haUrl: 'http://ha.local:8123/'),
      haToken: 'tok',
    );
    final r = await repo.devices();
    expect(r.error, isNull);
    expect(r.devices.map((d) => d.name), ['Garmin Watch', '這支手機', 'Earbuds']);
    // 22:30 bedtime → 22:00 reminders; today's is still ahead at 21:00.
    expect(
      sched.scheduled.values
          .map((n) => n.at)
          .reduce((a, b) => a.isBefore(b) ? a : b),
      t(29, 22),
    );
    expect(sched.scheduled, hasLength(7));
  });

  testWidgets('UI: missed-night banner and low-battery banner', (tester) async {
    final secrets = MemorySecretStore();
    await secrets.write('ha-token', 'tok');
    await tester.runAsync(
      () => store.put(
        'settings',
        'status',
        const StatusSettings(haUrl: 'http://ha.local').toJson(),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeProvider.overrideWithValue(store),
          healthProvider.overrideWithValue(health),
          batteryProvider.overrideWithValue(
            FakeBatterySource(level: 80, charging: true),
          ),
          secretsProvider.overrideWithValue(secrets),
          schedulerProvider.overrideWithValue(MemoryScheduler()),
          httpProvider.overrideWithValue(ha),
          clockProvider.overrideWithValue(() => now),
        ],
        child: const SleepApp(),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('missing-11/28')), findsOneWidget);
    expect(find.textContaining('已用步數推估補上'), findsOneWidget);
    await tester.tap(find.text('電量'));
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }
    expect(
      tester.widget<Text>(find.byKey(const Key('low-banner'))).data,
      '睡前要充：Garmin Watch',
    );
  });
}
