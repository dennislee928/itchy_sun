import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/scoring.dart';
import '../providers.dart';

class FeedPage extends ConsumerStatefulWidget {
  const FeedPage({super.key});

  @override
  ConsumerState<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends ConsumerState<FeedPage> {
  bool _loading = false;

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final rep = await ref.read(signalRepoProvider).refresh();
    if (!mounted) return;
    setState(() => _loading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '更新 ${rep.fetched} 筆，共 ${rep.total} 筆'
          '${rep.errors.isEmpty ? '' : '\n失敗：${rep.errors.join('；')}'}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ranked = ref.watch(rankedProvider);
    final total = ref.watch(itemsProvider).value?.length ?? 0;
    final showNoise = ref.watch(showNoiseProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text('訊號 ${ranked.length} / $total'),
        actions: [
          IconButton(
            tooltip: showNoise ? '隱藏雜訊' : '顯示雜訊',
            icon: Icon(showNoise ? Icons.filter_alt_off : Icons.filter_alt),
            onPressed: ref.read(showNoiseProvider.notifier).toggle,
          ),
          IconButton(
            tooltip: '更新',
            icon: _loading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed: _loading ? null : _refresh,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ranked.isEmpty
            ? ListView(
                children: [
                  EmptyState(
                    icon: Icons.radar,
                    message: total == 0
                        ? '下拉更新來源'
                        : '沒有符合關注清單的訊號\n到「設定」加入套件、產品或關鍵字',
                  ),
                ],
              )
            : ListView.builder(
                itemCount: ranked.length,
                itemBuilder: (_, i) => _SignalCard(ranked[i]),
              ),
      ),
    );
  }
}

class _SignalCard extends ConsumerWidget {
  const _SignalCard(this.s);
  final Scored s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final it = s.item;
    final seen = ref.watch(seenProvider).value?.contains(it.id) ?? false;
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ExpansionTile(
        key: PageStorageKey(it.id),
        onExpansionChanged: (open) {
          if (open && !seen) ref.read(signalRepoProvider).markSeen(it.id);
        },
        title: Text(
          it.title.isEmpty ? it.id : it.title,
          style: TextStyle(
            fontWeight: seen ? FontWeight.normal : FontWeight.w600,
          ),
        ),
        subtitle: Wrap(
          spacing: 6,
          runSpacing: -8,
          children: [
            Text(
              it.id.startsWith('http') ? it.source : it.id,
              style: t.textTheme.bodySmall,
            ),
            for (final r in s.reasons.take(4))
              Chip(
                label: Text(r),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
              ),
          ],
        ),
        trailing: Text(
          s.score.toStringAsFixed(1),
          style: t.textTheme.titleMedium,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (it.summary.isNotEmpty) Text(it.summary),
          const SizedBox(height: 8),
          Text('來源：${it.sources.join(', ')}', style: t.textTheme.bodySmall),
          Row(
            children: [
              if (it.url != null)
                TextButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('開啟'),
                  onPressed: () => launchUrl(Uri.parse(it.url!)),
                ),
              TextButton.icon(
                key: Key('learn-${it.id}'),
                icon: const Icon(Icons.school),
                label: const Text('加入複習'),
                onPressed: () async {
                  await ref.read(studyRepoProvider).addFromItem(it);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('已加入複習')));
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
