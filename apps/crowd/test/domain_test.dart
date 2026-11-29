import 'dart:convert';
import 'dart:io';

import 'package:crowd/src/domain/baseline.dart';
import 'package:crowd/src/domain/commute.dart';
import 'package:crowd/src/domain/decision.dart';
import 'package:crowd/src/domain/occupancy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseOccupancy matches edge-proxy behaviour', () {
    expect(
      parseOccupancy(File('test/fixtures/shilin.html').readAsStringSync()),
      const [AreaCount('健身房', 55, 100), AreaCount('游泳池', 46, 200)],
    );
    expect(parseOccupancy('<p>健身房37人/ 容留80人</p>'), const [
      AreaCount('健身房', 37, 80),
    ]);
    expect(parseOccupancy('<script>健身房1人 / 容納2人</script>'), isEmpty);
  });

  test('hourOfWeek in Taipei', () {
    expect(hourOfWeek(DateTime.utc(2026, 11, 29, 8)), 6 * 24 + 16); // Sun 16:00
    expect(hourOfWeek(DateTime.utc(2026, 11, 29, 16, 30)), 0); // Mon 00:30
  });

  test('baseline mean, forecast, json', () {
    final at = DateTime.utc(2026, 11, 29, 8);
    var b = Baseline().add(at, 0.5).add(at, 0.7);
    expect(b.forecast(at, 2)[0], closeTo(0.6, 1e-9));
    expect(b.forecast(at, 2)[1], isNull);
    b = Baseline.fromJson(
      jsonDecode(jsonEncode(b.toJson())) as Map<String, Object?>,
    );
    expect(b.n[hourOfWeek(at)], 2);
  });

  group('decide', () {
    final now = DateTime(2026, 11, 29, 18, 0);

    test('quiet now → go now', () {
      final d = decide(
        now: now,
        liveRatio: 0.3,
        forecast: [0.3, 0.4, 0.5],
        commuteMinutes: 15,
      );
      expect(d.verdict, Verdict.goNow);
    });

    test('evening peak clears later → wait', () {
      // 18:00 busy, 19:00 busy, 20:00 quieter, 21:00 quiet.
      final d = decide(
        now: now,
        liveRatio: 0.9,
        forecast: [0.9, 0.85, 0.5, 0.3],
        commuteMinutes: 20,
      );
      expect(d.verdict, Verdict.wait);
      expect(d.waitMinutes, inInclusiveRange(60, 120));
      expect(d.expectedRatio, lessThanOrEqualTo(0.6));
    });

    test('busier than usual today: anomaly delays the recommendation', () {
      final usual = decide(
        now: now,
        liveRatio: 0.7,
        forecast: [0.7, 0.55, 0.4],
        commuteMinutes: 10,
      );
      final busy = decide(
        now: now,
        liveRatio: 0.95,
        forecast: [0.7, 0.55, 0.4],
        commuteMinutes: 10,
      );
      expect(busy.waitMinutes, greaterThan(usual.waitMinutes));
    });

    test('never below threshold → best later or go now', () {
      final d = decide(
        now: now,
        liveRatio: 0.95,
        forecast: [0.95, 0.9, 0.8, 0.85],
        commuteMinutes: 10,
      );
      expect(d.verdict, Verdict.bestLater);
      expect(d.expectedRatio, lessThan(0.95));
    });

    test('live only (no history) answers near-term', () {
      expect(
        decide(
          now: now,
          liveRatio: 0.2,
          forecast: const [],
          commuteMinutes: 15,
        ).verdict,
        Verdict.goNow,
      );
      expect(
        decide(
          now: now,
          liveRatio: null,
          forecast: const [],
          commuteMinutes: 15,
        ).verdict,
        Verdict.unknown,
      );
    });
  });

  group('commute', () {
    final eta = jsonDecode(
      File('test/fixtures/bus_eta.json').readAsStringSync(),
    ) as List<Object?>;

    test('next bus filters by stop and direction, ignores non-running', () {
      expect(nextBusSeconds(eta, stop: '士林運動中心', direction: 0), 180);
      expect(nextBusSeconds(eta, stop: '士林運動中心'), 60);
      expect(nextBusSeconds(eta, stop: '捷運劍潭站'), isNull);
    });

    test('bikes + commute minutes + trip json', () {
      expect(
        bikesAvailable([
          {'StationUID': 'TPE500101001', 'AvailableRentBikes': 7},
        ], 'TPE500101001'),
        7,
      );
      const t = Trip(
        id: 't',
        name: '回家→健身',
        venueId: 'tpe-shilin',
        walkMinutes: 5,
        busCity: 'Taipei',
        busRoute: '620',
        busStop: '士林運動中心',
        rideMinutes: 12,
      );
      expect(commuteMinutes(t, busWaitSeconds: 181), 5 + 12 + 4);
      expect(Trip.fromJson(t.toJson()).toJson(), t.toJson());
    });
  });
}
