import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories.dart';
import '../domain/devices.dart';
import '../domain/sleep.dart';
import '../providers.dart';

const kindLabel = {
  SourceKind.manual: '手動',
  SourceKind.garmin: 'Garmin',
  SourceKind.wearable: '其他穿戴',
  SourceKind.phoneInBed: '手機在床',
  SourceKind.stepsGap: '步數推估',
};

const kindColor = {
  SourceKind.manual: Colors.teal,
  SourceKind.garmin: Colors.indigo,
  SourceKind.wearable: Colors.blue,
  SourceKind.phoneInBed: Colors.blueGrey,
  SourceKind.stepsGap: Colors.amber,
};

String hm(Duration d) =>
    '${d.inHours}h${(d.inMinutes % 60).toString().padLeft(2, '0')}';
String clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class NightsPage extends ConsumerWidget {
  const NightsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nights = ref.watch(nightsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('睡眠'),
        actions: [
          IconButton(
            tooltip: '授權健康資料',
            icon: const Icon(Icons.health_and_safety),
            onPressed: () async {
              await ref.read(healthProvider).authorize();
              ref.invalidate(nightsProvider);
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: '手動補登',
        onPressed: () => _addManual(context, ref),
        child: const Icon(Icons.edit_calendar),
      ),
      body: nights.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) => RefreshIndicator(
          onRefresh: () => ref.refresh(nightsProvider.future),
          child: ListView(children: [for (final n in list) _NightTile(n)]),
        ),
      ),
    );
  }

  Future<void> _addManual(BuildContext context, WidgetRef ref) async {
    final now = ref.read(clockProvider)();
    final bed = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 23, minute: 30),
      helpText: '昨晚幾點睡著',
    );
    if (bed == null || !context.mounted) return;
    final wake = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 7, minute: 0),
      helpText: '幾點醒來',
    );
    if (wake == null) return;
    final today = DateTime(now.year, now.month, now.day);
    var start = today.add(Duration(hours: bed.hour, minutes: bed.minute));
    if (bed.hour >= 18) start = start.subtract(const Duration(days: 1));
    var end = today.add(Duration(hours: wake.hour, minutes: wake.minute));
    if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
    await ref.read(sleepRepoProvider).addManual(start, end);
    ref.invalidate(nightsProvider);
  }
}

class _NightTile extends StatelessWidget {
  const _NightTile(this.n);
  final NightSummary n;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final label = '${n.night.month}/${n.night.day}';
    return Card(
      key: Key('night-$label'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('$label 晚', style: t.titleSmall),
                const Spacer(),
                Text(
                  n.timeline.isEmpty ? '沒有資料' : hm(n.asleep),
                  style: t.titleMedium,
                ),
              ],
            ),
            if (n.timeline.isNotEmpty) ...[
              const SizedBox(height: 6),
              _Timeline(n),
              const SizedBox(height: 4),
              Text(
                '${clock(n.bedtime!)} → ${clock(n.wake!)} · 主要：${kindLabel[n.primary]}'
                '${n.backfilled ? ' · 已補：${n.kinds.where((k) => k != n.primary).map((k) => kindLabel[k]).join('、')}' : ''}',
                style: t.bodySmall,
              ),
            ],
            if (n.garminMissing)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  n.timeline.isEmpty
                      ? '⚠ Garmin 漏記，也沒有其他來源，可手動補登'
                      : '⚠ Garmin 漏記，已用${kindLabel[n.primary]}補上',
                  key: Key('missing-$label'),
                  style: t.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 18:00 → 18:00 bar, coloured by source.
class _Timeline extends StatelessWidget {
  const _Timeline(this.n);
  final NightSummary n;

  @override
  Widget build(BuildContext context) {
    final w = nightWindow(n.night);
    const span = 24 * 60.0;
    return LayoutBuilder(
      builder: (_, c) => SizedBox(
        height: 14,
        child: Stack(
          children: [
            Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
            for (final p in n.timeline)
              Positioned(
                left: c.maxWidth * p.start.difference(w.from).inMinutes / span,
                width: c.maxWidth * p.end.difference(p.start).inMinutes / span,
                top: 0,
                bottom: 0,
                child: Container(color: kindColor[p.kind]),
              ),
          ],
        ),
      ),
    );
  }
}

class DevicesPage extends ConsumerWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(devicesProvider);
    final threshold = ref.watch(settingsProvider).value?.threshold ?? 30;
    return Scaffold(
      appBar: AppBar(title: const Text('裝置電量')),
      body: d.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (r) {
          final low = needsCharging(r.devices, threshold: threshold);
          return RefreshIndicator(
            onRefresh: () => ref.refresh(devicesProvider.future),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (low.isNotEmpty)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(
                      leading: const Icon(Icons.battery_alert),
                      title: Text(
                        '睡前要充：${low.map((x) => x.name).join('、')}',
                        key: const Key('low-banner'),
                      ),
                    ),
                  ),
                if (r.error != null)
                  Text(
                    r.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (r.devices.isEmpty)
                  const EmptyState(
                    icon: Icons.devices_other,
                    message: '到設定連接 Home Assistant 以顯示居家與穿戴裝置電量',
                  ),
                for (final x in r.devices)
                  ListTile(
                    leading: Icon(
                      x.charging
                          ? Icons.battery_charging_full
                          : (x.level < threshold
                                ? Icons.battery_alert
                                : Icons.battery_std),
                    ),
                    title: Text(x.name),
                    subtitle: Text(
                      x.source == DeviceSource.phone ? '手機' : 'Home Assistant',
                    ),
                    trailing: Text('${x.level}%'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _url = TextEditingController();
  final _token = TextEditingController();
  TimeOfDay _bed = const TimeOfDay(hour: 22, minute: 30);
  int _threshold = 30;
  bool _loaded = false;

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider).value;
    if (!_loaded && s != null) {
      _loaded = true;
      _url.text = s.haUrl ?? '';
      _bed = TimeOfDay(
        hour: s.bedtimeMinutes ~/ 60,
        minute: s.bedtimeMinutes % 60,
      );
      _threshold = s.threshold;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('ha-url'),
            controller: _url,
            decoration: const InputDecoration(
              labelText: 'Home Assistant 網址',
              hintText: 'http://homeassistant.local:8123',
            ),
          ),
          TextField(
            key: const Key('ha-token'),
            controller: _token,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: '長期存取權杖（留空 = 不變）',
              helperText: '存在 Keychain / Keystore',
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('就寢時間'),
            subtitle: const Text('前 30 分鐘提醒檢查充電'),
            trailing: TextButton(
              child: Text(_bed.format(context)),
              onPressed: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: _bed,
                );
                if (t != null) setState(() => _bed = t);
              },
            ),
          ),
          Row(
            children: [
              Text('低電量門檻 $_threshold%'),
              Expanded(
                child: Slider(
                  value: _threshold.toDouble(),
                  min: 10,
                  max: 80,
                  divisions: 14,
                  onChanged: (v) => setState(() => _threshold = v.round()),
                ),
              ),
            ],
          ),
          FilledButton(
            key: const Key('save-settings'),
            onPressed: () async {
              await ref
                  .read(statusRepoProvider)
                  .saveSettings(
                    StatusSettings(
                      haUrl: _url.text.trim().isEmpty ? null : _url.text.trim(),
                      bedtimeMinutes: _bed.hour * 60 + _bed.minute,
                      threshold: _threshold,
                    ),
                    haToken: _token.text.trim().isEmpty
                        ? null
                        : _token.text.trim(),
                  );
              _token.clear();
              ref.invalidate(settingsProvider);
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('已儲存')));
              }
            },
            child: const Text('儲存'),
          ),
        ],
      ),
    );
  }
}
