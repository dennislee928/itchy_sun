import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/crowd_repository.dart';
import '../domain/commute.dart';
import '../domain/decision.dart';
import '../domain/venues.dart';
import '../providers.dart';

String pct(double? r) => r == null ? '–' : '${(r * 100).round()}%';

class TripsPage extends ConsumerWidget {
  const TripsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statuses = ref.watch(tripStatusProvider);
    final trips = ref.watch(tripsProvider).value ?? const <Trip>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('出發決策'),
        actions: [
          IconButton(
            tooltip: '重新整理',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(snapshotsProvider),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: '新增行程',
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => const TripDialog(),
        ),
        child: const Icon(Icons.add),
      ),
      body: trips.isEmpty
          ? const EmptyState(
              icon: Icons.route,
              message: '新增「家 → 運動中心」行程，\n看現在出發還是晚點再去',
            )
          : statuses.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (list) => ListView(
                padding: const EdgeInsets.all(12),
                children: [for (final s in list) _TripCard(s)],
              ),
            ),
    );
  }
}

class _TripCard extends ConsumerWidget {
  const _TripCard(this.s);
  final TripStatus s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final d = s.decision;
    final color = switch (d.verdict) {
      Verdict.goNow => Colors.green,
      Verdict.wait => Colors.orange,
      Verdict.bestLater => Colors.deepOrange,
      Verdict.unknown => t.colorScheme.outline,
    };
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color,
          child: const Icon(Icons.directions_walk, color: Colors.white),
        ),
        title: Text(s.trip.name),
        subtitle: Text(
          [
            '${venueById(s.trip.venueId)?.name ?? s.trip.venueId} · ${s.trip.area}',
            d.reason,
            '通勤 ${s.commuteMinutes} 分'
                '${s.busWaitSeconds != null ? '（公車 ${(s.busWaitSeconds! / 60).ceil()} 分後到）' : ''}'
                '${s.bikes != null ? ' · YouBike ${s.bikes} 台' : ''}',
          ].where((x) => x.isNotEmpty).join('\n'),
        ),
        isThreeLine: true,
        trailing: Text(
          d.headline,
          key: Key('verdict-${s.trip.id}'),
          style: t.textTheme.titleMedium?.copyWith(color: color),
        ),
        onLongPress: () => ref.read(repoProvider).deleteTrip(s.trip),
      ),
    );
  }
}

class VenuesPage extends ConsumerWidget {
  const VenuesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snaps = ref.watch(snapshotsProvider);
    final hasProxy = ref.watch(proxyProvider).value != null;
    return Scaffold(
      appBar: AppBar(title: const Text('場館人數')),
      body: snaps.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) => RefreshIndicator(
          onRefresh: () => ref.refresh(snapshotsProvider.future),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              for (final s in list) _VenueCard(s, canReport: hasProxy),
            ],
          ),
        ),
      ),
    );
  }
}

class _VenueCard extends ConsumerWidget {
  const _VenueCard(this.s, {required this.canReport});
  final VenueSnapshot s;
  final bool canReport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final src = switch (s.source) {
      DataSource.proxy => '代理伺服器',
      DataSource.direct => '直接讀取官網',
      DataSource.none => s.venue.scrapable ? '暫時無法取得' : '官網以 JS 顯示，需群眾回報',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.venue.name, style: t.textTheme.titleMedium),
            Text(src, style: t.textTheme.bodySmall),
            const SizedBox(height: 8),
            for (final a in s.areas) ...[
              Text(
                '${a.area} ${a.count} / ${a.capacity}（${pct(a.ratio)}）',
                key: Key('area-${s.venue.id}-${a.area}'),
              ),
              LinearProgressIndicator(value: a.ratio.clamp(0, 1)),
              const SizedBox(height: 6),
              _ForecastBars(s.forecast[a.area] ?? const []),
            ],
            if (s.reportRatio != null)
              Text('群眾回報：約 ${pct(s.reportRatio)}（${s.reportCount} 則）'),
            if (canReport)
              Wrap(
                spacing: 8,
                children: [
                  for (final (lv, label) in [
                    ('empty', '空'),
                    ('ok', '普通'),
                    ('busy', '擠'),
                  ])
                    OutlinedButton(
                      onPressed: () async {
                        final ok = await ref
                            .read(repoProvider)
                            .report(s.venue.id, lv);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(ok ? '感謝回報' : '回報失敗（10 分鐘內只能回報一次）'),
                            ),
                          );
                        }
                        ref.invalidate(snapshotsProvider);
                      },
                      child: Text(label),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Next 12 hours of expected occupancy; empty slots = no history yet.
class _ForecastBars extends StatelessWidget {
  const _ForecastBars(this.values);
  final List<double?> values;

  @override
  Widget build(BuildContext context) {
    if (values.every((v) => v == null)) {
      return const Text('尚無歷史基準（持續使用會自動累積）', style: TextStyle(fontSize: 12));
    }
    final c = Theme.of(context).colorScheme;
    return SizedBox(
      height: 36,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final v in values)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 1),
                height: v == null ? 2 : 4 + 32 * v.clamp(0, 1),
                color: v == null
                    ? c.outlineVariant
                    : (v > 0.6 ? c.error : c.primary),
              ),
            ),
        ],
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
  final _key = TextEditingController();
  bool _loaded = false;
  bool _keyLoaded = false;

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(proxyProvider);
    if (!_loaded && p.hasValue) {
      _loaded = true;
      _url.text = p.value ?? '';
    }
    final k = ref.watch(placesKeyProvider);
    if (!_keyLoaded && k.hasValue) {
      _keyLoaded = true;
      _key.text = k.value ?? '';
    }
    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('places-key'),
            controller: _key,
            obscureText: true,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Google Places API key',
              helperText: '用來搜尋附近健身房。請在 Google Cloud 把 key 限制為 Places API (New) 與此 App 的 bundle id。',
              helperMaxLines: 3,
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            key: const Key('proxy-url'),
            controller: _url,
            decoration: const InputDecoration(
              labelText: 'edge-proxy 網址（選填）',
              hintText: 'https://itch-edge-proxy.<you>.workers.dev',
              helperText: '有代理：公車/YouBike、群眾回報、共享歷史。沒有代理：直接讀官網人數，基準存在本機。',
              helperMaxLines: 3,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              await ref
                  .read(repoProvider)
                  .setProxyUrl(
                    _url.text.trim().isEmpty ? null : _url.text.trim(),
                  );
              await ref
                  .read(repoProvider)
                  .setPlacesKey(
                    _key.text.trim().isEmpty ? null : _key.text.trim(),
                  );
              ref.invalidate(proxyProvider);
              ref.invalidate(placesKeyProvider);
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

class TripDialog extends ConsumerStatefulWidget {
  const TripDialog({super.key});

  @override
  ConsumerState<TripDialog> createState() => _TripDialogState();
}

class _TripDialogState extends ConsumerState<TripDialog> {
  final _name = TextEditingController(text: '家 → 運動中心');
  final _walk = TextEditingController(text: '10');
  final _ride = TextEditingController(text: '0');
  final _route = TextEditingController();
  final _stop = TextEditingController();
  String _venue = venues.first.id;
  String _area = '健身房';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('新增行程'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: '名稱'),
          ),
          DropdownButton<String>(
            isExpanded: true,
            value: _venue,
            items: [
              for (final v in venues)
                DropdownMenuItem(value: v.id, child: Text(v.name)),
            ],
            onChanged: (v) => setState(() => _venue = v!),
          ),
          DropdownButton<String>(
            isExpanded: true,
            value: _area,
            items: const [
              DropdownMenuItem(value: '健身房', child: Text('健身房')),
              DropdownMenuItem(value: '游泳池', child: Text('游泳池')),
            ],
            onChanged: (v) => setState(() => _area = v!),
          ),
          TextField(
            controller: _walk,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '步行（分）'),
          ),
          TextField(
            controller: _route,
            decoration: const InputDecoration(labelText: '公車路線（選填，台北市）'),
          ),
          TextField(
            controller: _stop,
            decoration: const InputDecoration(labelText: '上車站名（選填）'),
          ),
          TextField(
            controller: _ride,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '乘車（分）'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () async {
          final bus =
              _route.text.trim().isNotEmpty && _stop.text.trim().isNotEmpty;
          await ref
              .read(repoProvider)
              .saveTrip(
                Trip(
                  id: 'trip-${DateTime.now().microsecondsSinceEpoch}',
                  name: _name.text.trim(),
                  venueId: _venue,
                  area: _area,
                  walkMinutes: int.tryParse(_walk.text) ?? 10,
                  rideMinutes: int.tryParse(_ride.text) ?? 0,
                  busCity: bus ? 'Taipei' : null,
                  busRoute: bus ? _route.text.trim() : null,
                  busStop: bus ? _stop.text.trim() : null,
                ),
              );
          if (context.mounted) Navigator.pop(context);
        },
        child: const Text('儲存'),
      ),
    ],
  );
}
