import 'dart:convert';

import 'package:core_notify/core_notify.dart';
import 'package:core_storage/core_storage.dart';
import 'package:http/http.dart' as http;
import 'package:native_bridge/native_bridge.dart';

import '../domain/devices.dart';
import '../domain/sleep.dart';
import 'health_gateway.dart';

class SleepRepository {
  SleepRepository({
    required this.store,
    required this.health,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const manual = 'manual';
  final DocumentStore store;
  final HealthGateway health;
  final DateTime Function() _clock;

  Future<void> addManual(DateTime start, DateTime end) => store.put(
    manual,
    '${start.millisecondsSinceEpoch}',
    Segment(
      start,
      end,
      Stage.asleep,
      SourceKind.manual,
      sourceName: '手動',
    ).toJson(),
  );

  Future<void> deleteManual(DateTime start) =>
      store.delete(manual, '${start.millisecondsSinceEpoch}');

  /// The last [count] completed-or-current nights, newest first.
  Future<List<NightSummary>> nights({int count = 14}) async {
    // At 21:00 tonight hasn't happened yet: the latest night is the one that
    // contains (now − 12 h).
    final last = nightOf(_clock().subtract(const Duration(hours: 12)));
    final first = last.subtract(Duration(days: count - 1));
    final from = nightWindow(first).from;
    final to = nightWindow(last).to;
    final segs = [
      ...await health.sleep(from, to),
      for (final d in await store.list(manual)) Segment.fromJson(d.data),
    ];
    final steps = await health.steps(from, to);
    final garminSeen = segs.any((s) => s.kind == SourceKind.garmin);

    final out = <NightSummary>[];
    for (var i = 0; i < count; i++) {
      final n = last.subtract(Duration(days: i));
      final w = nightWindow(n);
      final own = segs
          .where((s) => s.end.isAfter(w.from) && s.start.isBefore(w.to))
          .toList();
      final hasMeasured = own.any(
        (s) =>
            s.isSleep &&
            (s.kind == SourceKind.garmin ||
                s.kind == SourceKind.wearable ||
                s.kind == SourceKind.manual),
      );
      if (!hasMeasured) {
        final est = inferFromSteps(n, steps);
        if (est != null) own.add(est);
      }
      out.add(mergeNight(n, own, expectGarmin: garminSeen));
    }
    return out;
  }
}

abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class MemorySecretStore implements SecretStore {
  final _m = <String, String>{};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _m.remove(key) : _m[key] = value;
}

class StatusSettings {
  const StatusSettings({
    this.haUrl,
    this.bedtimeMinutes = 22 * 60 + 30,
    this.threshold = 30,
  });
  final String? haUrl;

  /// Minutes after midnight.
  final int bedtimeMinutes;
  final int threshold;

  Map<String, Object?> toJson() => {
    'haUrl': haUrl,
    'bedtime': bedtimeMinutes,
    'threshold': threshold,
  };
  factory StatusSettings.fromJson(Map<String, Object?> j) => StatusSettings(
    haUrl: j['haUrl'] as String?,
    bedtimeMinutes: (j['bedtime'] as num?)?.toInt() ?? 22 * 60 + 30,
    threshold: (j['threshold'] as num?)?.toInt() ?? 30,
  );
}

class StatusRepository {
  StatusRepository({
    required this.store,
    required this.client,
    required this.secrets,
    required this.battery,
    required this.scheduler,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DocumentStore store;
  final http.Client client;
  final SecretStore secrets;
  final BatterySource battery;
  final NoteScheduler scheduler;
  final DateTime Function() _clock;

  Future<StatusSettings> settings() async {
    final d = await store.get('settings', 'status');
    return d == null ? const StatusSettings() : StatusSettings.fromJson(d.data);
  }

  Future<void> saveSettings(StatusSettings s, {String? haToken}) async {
    await store.put('settings', 'status', s.toJson());
    if (haToken != null) {
      await secrets.write('ha-token', haToken.isEmpty ? null : haToken);
    }
    await scheduleBedtimeChecks();
  }

  /// Phone battery plus Home Assistant batteries (if configured).
  Future<({List<DeviceBattery> devices, String? error})> devices() async {
    final out = <DeviceBattery>[];
    String? error;
    final b = await battery.battery();
    if (b.level >= 0) {
      out.add(
        DeviceBattery(
          id: 'phone',
          name: '這支手機',
          level: b.level,
          charging: b.charging,
          source: DeviceSource.phone,
          updatedAt: _clock(),
        ),
      );
    }
    final s = await settings();
    final token = await secrets.read('ha-token');
    if (s.haUrl != null && s.haUrl!.isNotEmpty && token != null) {
      try {
        final base = s.haUrl!.replaceAll(RegExp(r'/+$'), '');
        final res = await client
            .get(
              Uri.parse('$base/api/states'),
              headers: {'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          out.addAll(
            parseHaBatteries(
              jsonDecode(utf8.decode(res.bodyBytes)) as List<Object?>,
            ),
          );
        } else {
          error = 'Home Assistant HTTP ${res.statusCode}';
        }
      } on Object catch (e) {
        error = 'Home Assistant: $e';
      }
    }
    out.sort((a, b) => a.level.compareTo(b.level));
    return (devices: out, error: error);
  }

  /// Reminders for the next 7 bedtimes (30 min before) to check chargers.
  Future<List<PlannedNote>> scheduleBedtimeChecks() async {
    final s = await settings();
    final now = _clock();
    final notes = [
      for (var d = 0; d < 7; d++)
        PlannedNote(
          key: 'bedtime-$d',
          at: DateTime(
            now.year,
            now.month,
            now.day + d,
          ).add(Duration(minutes: s.bedtimeMinutes - 30)),
          title: '睡前檢查',
          body: '手錶、耳機、手機該充電了嗎？',
          payload: 'devices',
        ),
    ];
    final plan = planNotes(notes, now: now);
    await scheduler.cancelAll();
    for (final n in plan) {
      await scheduler.schedule(n);
    }
    return plan;
  }
}
