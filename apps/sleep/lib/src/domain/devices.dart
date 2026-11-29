enum DeviceSource { phone, homeAssistant }

class DeviceBattery {
  const DeviceBattery({
    required this.id,
    required this.name,
    required this.level,
    required this.source,
    this.charging = false,
    this.updatedAt,
  });

  final String id;
  final String name;

  /// 0–100.
  final int level;
  final bool charging;
  final DeviceSource source;
  final DateTime? updatedAt;
}

/// Battery entities from Home Assistant `GET /api/states`.
///
/// Picks `sensor.*` with `device_class: battery` and a numeric `%` state;
/// charging comes from a sibling `binary_sensor` with
/// `device_class: battery_charging` sharing the entity's object-id prefix,
/// or a `sensor.*_battery_state` reading "charging".
List<DeviceBattery> parseHaBatteries(List<Object?> states) {
  final all = states.cast<Map<String, Object?>>();
  final chargingPrefixes = <String>{};
  for (final s in all) {
    final id = s['entity_id']! as String;
    final attrs =
        (s['attributes'] as Map?)?.cast<String, Object?>() ?? const {};
    final isCharging =
        (attrs['device_class'] == 'battery_charging' && s['state'] == 'on') ||
        (id.endsWith('_battery_state') &&
            '${s['state']}'.toLowerCase() == 'charging');
    if (isCharging) chargingPrefixes.add(_prefix(id));
  }
  final out = <DeviceBattery>[];
  for (final s in all) {
    final id = s['entity_id']! as String;
    if (!id.startsWith('sensor.')) continue;
    final attrs =
        (s['attributes'] as Map?)?.cast<String, Object?>() ?? const {};
    if (attrs['device_class'] != 'battery') continue;
    final level = double.tryParse('${s['state']}');
    if (level == null) continue;
    out.add(
      DeviceBattery(
        id: id,
        name:
            (attrs['friendly_name'] as String?)?.replaceAll(
              RegExp(r'\s*(Battery( Level)?|電量)$', caseSensitive: false),
              '',
            ) ??
            id,
        level: level.round().clamp(0, 100),
        charging: chargingPrefixes.contains(_prefix(id)),
        source: DeviceSource.homeAssistant,
        updatedAt: DateTime.tryParse('${s['last_updated']}'),
      ),
    );
  }
  out.sort((a, b) => a.level.compareTo(b.level));
  return out;
}

String _prefix(String entityId) {
  final obj = entityId.split('.').last;
  return obj.replaceAll(
    RegExp(r'_(battery(_level|_state|_charging)?|charging)$'),
    '',
  );
}

/// Devices that should go on the charger before bed.
List<DeviceBattery> needsCharging(
  Iterable<DeviceBattery> ds, {
  int threshold = 30,
}) => [
  for (final d in ds)
    if (!d.charging && d.level < threshold) d,
];
