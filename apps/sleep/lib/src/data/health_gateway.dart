import 'package:health/health.dart';

import '../domain/sleep.dart';

abstract interface class HealthGateway {
  Future<bool> authorize();
  Future<List<Segment>> sleep(DateTime from, DateTime to);
  Future<List<StepSample>> steps(DateTime from, DateTime to);
}

const _stageOf = {
  HealthDataType.SLEEP_ASLEEP: Stage.asleep,
  HealthDataType.SLEEP_DEEP: Stage.deep,
  HealthDataType.SLEEP_LIGHT: Stage.light,
  HealthDataType.SLEEP_REM: Stage.rem,
  HealthDataType.SLEEP_AWAKE: Stage.awake,
  HealthDataType.SLEEP_IN_BED: Stage.inBed,
};

/// HealthKit (iOS) / Health Connect (Android). Garmin Connect writes sleep
/// to both; see docs/spikes/D1-garmin-sleep-sources.md.
class DeviceHealthGateway implements HealthGateway {
  DeviceHealthGateway([Health? health]) : _h = health ?? Health();
  final Health _h;
  bool _configured = false;

  List<HealthDataType> get _types => [..._stageOf.keys, HealthDataType.STEPS];

  Future<void> _ensure() async {
    if (_configured) return;
    await _h.configure();
    _configured = true;
  }

  @override
  Future<bool> authorize() async {
    await _ensure();
    return _h.requestAuthorization(
      _types,
      permissions: [for (final _ in _types) HealthDataAccess.READ],
    );
  }

  @override
  Future<List<Segment>> sleep(DateTime from, DateTime to) async {
    await _ensure();
    final pts = await _h.getHealthDataFromTypes(
      types: _stageOf.keys.toList(),
      startTime: from,
      endTime: to,
    );
    return [
      for (final p in pts)
        Segment(
          p.dateFrom,
          p.dateTo,
          _stageOf[p.type]!,
          classifySource(
            sourceName: p.sourceName,
            sourceId: p.sourceId,
            deviceModel: p.deviceModel,
          ),
          sourceName: p.sourceName,
        ),
    ];
  }

  @override
  Future<List<StepSample>> steps(DateTime from, DateTime to) async {
    await _ensure();
    final pts = await _h.getHealthDataFromTypes(
      types: [HealthDataType.STEPS],
      startTime: from,
      endTime: to,
    );
    return [
      for (final p in pts)
        if (p.value is NumericHealthValue)
          StepSample(
            p.dateFrom,
            p.dateTo,
            (p.value as NumericHealthValue).numericValue.round(),
          ),
    ];
  }
}

class FakeHealthGateway implements HealthGateway {
  FakeHealthGateway({this.segments = const [], this.stepSamples = const []});
  List<Segment> segments;
  List<StepSample> stepSamples;

  @override
  Future<bool> authorize() async => true;
  @override
  Future<List<Segment>> sleep(DateTime from, DateTime to) async => [
    for (final s in segments)
      if (s.end.isAfter(from) && s.start.isBefore(to)) s,
  ];
  @override
  Future<List<StepSample>> steps(DateTime from, DateTime to) async => [
    for (final s in stepSamples)
      if (s.end.isAfter(from) && s.start.isBefore(to)) s,
  ];
}
