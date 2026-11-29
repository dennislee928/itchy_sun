import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/places_client.dart';
import '../domain/gym.dart';
import '../providers.dart';

String fmtDistance(double m) =>
    m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1)} km';

/// All public and private gyms within the chosen radius, with a crowd number.
class NearbyPage extends ConsumerStatefulWidget {
  const NearbyPage({super.key, this.onOpenSettings});
  final VoidCallback? onOpenSettings;

  @override
  ConsumerState<NearbyPage> createState() => _NearbyPageState();
}

class _NearbyPageState extends ConsumerState<NearbyPage> {
  double? _drag;
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final km = _drag ?? ref.watch(radiusProvider).value ?? 2;
    final nearby = ref.watch(nearbyProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('附近健身房'),
        actions: [
          IconButton(
            tooltip: '重新整理',
            icon: const Icon(Icons.my_location),
            onPressed: () {
              ref.invalidate(locationProvider);
              ref.invalidate(snapshotsProvider);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                const Text('範圍'),
                Expanded(
                  child: Slider(
                    key: const Key('radius'),
                    min: 0.5,
                    max: 20,
                    divisions: 39,
                    value: km.clamp(0.5, 20),
                    label: '${km.toStringAsFixed(1)} km',
                    onChanged: (v) => setState(() => _drag = v),
                    onChangeEnd: (v) async {
                      await ref.read(radiusProvider.notifier).set(v);
                      if (mounted) setState(() => _drag = null);
                    },
                  ),
                ),
                SizedBox(
                  width: 64,
                  child: Text(
                    '${km.toStringAsFixed(1)} km',
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<_Filter>(
              segments: const [
                ButtonSegment(value: _Filter.all, label: Text('全部')),
                ButtonSegment(value: _Filter.public, label: Text('公立')),
                ButtonSegment(
                  value: _Filter.private,
                  label: Text('私人', key: Key('filter-private')),
                ),
              ],
              selected: {_filter},
              onSelectionChanged: (s) => setState(() => _filter = s.first),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: nearby.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) =>
                  _ErrorView(e, onOpenSettings: widget.onOpenSettings),
              data: (list) {
                final shown = [
                  for (final n in list)
                    if (_filter == _Filter.all ||
                        (_filter == _Filter.public) == n.gym.isPublic)
                      n,
                ];
                if (shown.isEmpty) {
                  return const EmptyState(
                    icon: Icons.fitness_center,
                    message: '這個範圍內沒有找到健身房，\n試著把範圍拉大',
                  );
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(nearbyProvider.future),
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                    itemCount: shown.length + 1,
                    itemBuilder: (_, i) => i == shown.length
                        ? const _Legend()
                        : _GymCard(shown[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

enum _Filter { all, public, private }

class _ErrorView extends StatelessWidget {
  const _ErrorView(this.error, {this.onOpenSettings});
  final Object error;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) => switch (error) {
    PlacesKeyMissing() => EmptyState(
      icon: Icons.key,
      message: '需要 Google Places API key\n才能搜尋附近的健身房',
      action: FilledButton(
        onPressed: onOpenSettings,
        child: const Text('前往設定'),
      ),
    ),
    LocationException(:final message) => EmptyState(
      icon: Icons.location_off,
      message: message,
    ),
    PlacesException(:final status, :final message) => EmptyState(
      icon: Icons.cloud_off,
      message: 'Google Places 錯誤 $status\n$message',
    ),
    _ => EmptyState(icon: Icons.error_outline, message: '$error'),
  };
}

class _GymCard extends ConsumerWidget {
  const _GymCard(this.n);
  final NearbyGym n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final e = n.estimate;
    final color = switch (e.source) {
      EstimateSource.closed => c.outline,
      _ when e.ratio >= 0.7 => c.error,
      _ when e.ratio >= 0.35 => c.tertiary,
      _ => c.primary,
    };
    final (srcLabel, srcIcon) = switch (e.source) {
      EstimateSource.live => ('即時人數', Icons.sensors),
      EstimateSource.reports => ('${e.reportCount} 則回報', Icons.groups),
      EstimateSource.model => ('依時段估計', Icons.schedule),
      EstimateSource.closed => ('休息中', Icons.nightlight),
    };
    final people = switch (e.source) {
      EstimateSource.closed => '—',
      EstimateSource.live => '${e.people} 人',
      _ => '約 ${e.people} 人',
    };
    return Card(
      key: Key('gym-${n.gym.id}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) => _GymSheet(n),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.gym.name,
                      style: t.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _Tag(n.gym.isPublic ? '公立' : '私人'),
                        Text(
                          fmtDistance(n.distanceM),
                          style: t.textTheme.bodySmall,
                        ),
                        if (n.gym.rating != null)
                          Text(
                            '★ ${n.gym.rating!.toStringAsFixed(1)}',
                            style: t.textTheme.bodySmall,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: e.ratio.clamp(0, 1),
                      color: color,
                      backgroundColor: c.surfaceContainerHighest,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 84,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      people,
                      key: Key('people-${n.gym.id}'),
                      style: t.textTheme.titleLarge?.copyWith(color: color),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Icon(srcIcon, size: 12, color: c.outline),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            srcLabel,
                            style: t.textTheme.labelSmall?.copyWith(
                              color: c.outline,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: c.secondaryContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, color: c.onSecondaryContainer),
      ),
    );
  }
}

class _GymSheet extends ConsumerWidget {
  const _GymSheet(this.n);
  final NearbyGym n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final e = n.estimate;
    final canReport = ref.watch(proxyProvider).value != null;
    final why = switch (e.source) {
      EstimateSource.live => '場館官網公布的即時人數。',
      EstimateSource.reports =>
        '最近 2 小時 ${e.reportCount} 則使用者回報，換算成估計容量 ${e.capacity} 人。',
      EstimateSource.model =>
        'Google 不開放「熱門時段」資料，這是依一般健身房的時段曲線 × 估計容量 ${e.capacity} 人推算，僅供參考。',
      EstimateSource.closed => 'Google 顯示目前未營業。',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(n.gym.name, style: t.textTheme.titleLarge),
          if (n.gym.address != null)
            Text(n.gym.address!, style: t.textTheme.bodySmall),
          const SizedBox(height: 12),
          Text(
            e.source == EstimateSource.closed
                ? '休息中'
                : '${e.source == EstimateSource.live ? '' : '約 '}${e.people} / ${e.capacity} 人 · ${e.level}',
            style: t.textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(why, style: t.textTheme.bodySmall),
          const SizedBox(height: 16),
          if (canReport) ...[
            const Text('現場人多嗎？'),
            const SizedBox(height: 6),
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
                          .report(n.gym.reportId, lv);
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(ok ? '感謝回報' : '回報失敗（10 分鐘內只能回報一次）'),
                          ),
                        );
                      }
                      ref.invalidate(nearbyProvider);
                    },
                    child: Text(label),
                  ),
              ],
            ),
          ] else
            Text('設定 edge-proxy 後可回報現場人數，讓估計更準。', style: t.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Text(
      '人數來源：即時（運動中心官網）＞ 使用者回報 ＞ 依時段估計。'
      'Google Places 不提供熱門時段/即時人潮，所以私人健身房多為估計值。'
      '每次最多列出 ${PlacesClient.types.length * 20} 間。',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}
