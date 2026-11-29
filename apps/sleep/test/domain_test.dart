import 'package:flutter_test/flutter_test.dart';
import 'package:sleep/src/domain/devices.dart';
import 'package:sleep/src/domain/sleep.dart';

DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);

void main() {
  final night = DateTime(2026, 11, 28);

  test('classifySource', () {
    expect(
      classifySource(
        sourceName: 'Connect',
        sourceId: 'com.garmin.connect.mobile',
      ),
      SourceKind.garmin,
    );
    expect(classifySource(sourceName: 'Oura'), SourceKind.wearable);
    expect(
      classifySource(sourceName: 'Dennis’s iPhone', deviceModel: 'iPhone'),
      SourceKind.phoneInBed,
    );
    expect(
      classifySource(sourceName: 'Apple Watch', deviceModel: 'Watch'),
      SourceKind.wearable,
    );
    expect(classifySource(sourceName: 'x', ownApp: true), SourceKind.manual);
  });

  test('nightOf: 18:00 boundary', () {
    expect(nightOf(t(29, 2)), night);
    expect(nightOf(t(28, 23)), night);
    expect(nightOf(t(29, 19)), DateTime(2026, 11, 29));
  });

  test('Garmin primary with stages; phone in-bed never backfills', () {
    final s = mergeNight(night, [
      Segment(t(28, 23), t(29, 1), Stage.light, SourceKind.garmin),
      Segment(t(29, 1), t(29, 2), Stage.deep, SourceKind.garmin),
      Segment(t(29, 2), t(29, 7), Stage.light, SourceKind.garmin),
      Segment(t(28, 22, 30), t(29, 7, 30), Stage.inBed, SourceKind.phoneInBed),
    ], expectGarmin: true);
    expect(s.primary, SourceKind.garmin);
    expect(s.asleep, const Duration(hours: 8));
    expect(s.stages[Stage.deep], 60);
    expect(s.garminMissing, isFalse);
    // In bed ≠ asleep: the phone's in-bed edges are not added.
    expect(s.kinds, {SourceKind.garmin});
  });

  test('Garmin dropout mid-night is backfilled by the watch', () {
    final s = mergeNight(night, [
      Segment(t(28, 23), t(29, 2), Stage.asleep, SourceKind.garmin),
      Segment(t(29, 4), t(29, 7), Stage.asleep, SourceKind.garmin),
      Segment(t(28, 23), t(29, 7), Stage.asleep, SourceKind.wearable),
    ]);
    expect(s.primary, SourceKind.garmin);
    expect(s.asleep, const Duration(hours: 8));
    expect(
      s.timeline.where((p) => p.kind == SourceKind.wearable).single.start,
      t(29, 2),
    );
    expect(s.backfilled, isTrue);
  });

  test('Garmin missing → steps-gap estimate, flagged', () {
    final steps = [
      StepSample(t(28, 21), t(28, 22, 50), 400),
      StepSample(t(29, 3), t(29, 3, 2), 12), // bathroom, tolerated
      StepSample(t(29, 7, 10), t(29, 7, 40), 900),
    ];
    final est = inferFromSteps(night, steps)!;
    expect(est.start, t(28, 23, 5));
    expect(est.end, t(29, 6, 55));
    final s = mergeNight(night, [est], expectGarmin: true);
    expect(s.primary, SourceKind.stepsGap);
    expect(s.garminMissing, isTrue);
  });

  test('manual entry overrides everything', () {
    final s = mergeNight(night, [
      Segment(t(29, 0), t(29, 6), Stage.asleep, SourceKind.manual),
      Segment(t(28, 23), t(29, 7), Stage.asleep, SourceKind.garmin),
    ]);
    expect(s.primary, SourceKind.manual);
    // Garmin fills 23:00–00:00 and 06:00–07:00 around the manual span.
    expect(s.asleep, const Duration(hours: 8));
  });

  test('far-off lower-priority data is not used to invent sleep', () {
    final s = mergeNight(night, [
      Segment(t(29, 0), t(29, 6), Stage.asleep, SourceKind.garmin),
      Segment(
        t(29, 9),
        t(29, 12),
        Stage.asleep,
        SourceKind.stepsGap,
      ), // 3 h after
    ]);
    expect(s.asleep, const Duration(hours: 6));
  });

  test('phone in-bed is used when it is the only source', () {
    final s = mergeNight(night, [
      Segment(t(28, 23), t(29, 7), Stage.inBed, SourceKind.phoneInBed),
    ]);
    expect(s.primary, SourceKind.phoneInBed);
    expect(s.asleep, const Duration(hours: 8));
  });

  test('empty night', () {
    final s = mergeNight(night, const []);
    expect(s.primary, isNull);
    expect(s.asleep, Duration.zero);
    expect(
      inferFromSteps(night, [StepSample(t(28, 20), t(29, 11), 5000)]),
      isNull,
    );
  });

  test('Home Assistant battery parsing + charging + needsCharging', () {
    final states = [
      {
        'entity_id': 'sensor.pixel_watch_battery_level',
        'state': '22',
        'attributes': {
          'device_class': 'battery',
          'unit_of_measurement': '%',
          'friendly_name': 'Pixel Watch Battery Level',
        },
        'last_updated': '2026-11-29T13:00:00+00:00',
      },
      {
        'entity_id': 'binary_sensor.pixel_watch_battery_charging',
        'state': 'off',
        'attributes': {'device_class': 'battery_charging'},
      },
      {
        'entity_id': 'sensor.iphone_battery_level',
        'state': '15',
        'attributes': {
          'device_class': 'battery',
          'friendly_name': 'iPhone Battery Level',
        },
      },
      {
        'entity_id': 'sensor.iphone_battery_state',
        'state': 'Charging',
        'attributes': <String, Object?>{},
      },
      {
        'entity_id': 'sensor.door_lock_battery',
        'state': 'unavailable',
        'attributes': {'device_class': 'battery'},
      },
      {
        'entity_id': 'sensor.living_room_temp',
        'state': '21.5',
        'attributes': {'device_class': 'temperature'},
      },
    ];
    final b = parseHaBatteries(states);
    expect(b.map((d) => d.name), ['iPhone', 'Pixel Watch']);
    expect(b.first.charging, isTrue);
    expect(needsCharging(b).map((d) => d.name), ['Pixel Watch']);
  });
}
