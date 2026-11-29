import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sources.dart';
import '../domain/scoring.dart';
import '../providers.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _c = {
    for (final k in ['packages', 'products', 'cwes', 'keywords', 'muted'])
      k: TextEditingController(),
  };
  double _min = 0;
  bool _loaded = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(Watchlist w) {
    if (_loaded) return;
    _loaded = true;
    _c['packages']!.text = w.packages.join(', ');
    _c['products']!.text = w.products.join(', ');
    _c['cwes']!.text = w.cwes.join(', ');
    _c['keywords']!.text = w.keywords.join(', ');
    _c['muted']!.text = w.muted.join(', ');
    _min = w.minScore;
  }

  Future<void> _save() async {
    final w = Watchlist(
      packages: Watchlist.parseList(_c['packages']!.text),
      products: Watchlist.parseList(_c['products']!.text),
      cwes: Watchlist.parseList(_c['cwes']!.text),
      keywords: Watchlist.parseList(_c['keywords']!.text),
      muted: Watchlist.parseList(_c['muted']!.text),
      minScore: _min,
    );
    await ref.read(signalRepoProvider).saveWatchlist(w);
    ref.invalidate(watchlistProvider);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已儲存關注清單')));
    }
  }

  Future<void> _toggle(List<SourceConfig> all, SourceConfig s, bool on) async {
    await ref.read(signalRepoProvider).saveSources([
      for (final x in all) x.id == s.id ? x.copyWith(enabled: on) : x,
    ]);
    ref.invalidate(sourcesProvider);
  }

  Future<void> _addSource(List<SourceConfig> all) async {
    final label = TextEditingController();
    final url = TextEditingController();
    final token = TextEditingController();
    var kind = SourceKind.feed;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('新增來源'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<SourceKind>(
                  value: kind,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: SourceKind.feed,
                      child: Text('RSS / Atom'),
                    ),
                    DropdownMenuItem(
                      value: SourceKind.sentinel,
                      child: Text('vuln-sentinel 報告 JSON'),
                    ),
                    DropdownMenuItem(
                      value: SourceKind.kev,
                      child: Text('CISA KEV'),
                    ),
                  ],
                  onChanged: (k) => set(() => kind = k!),
                ),
                TextField(
                  controller: label,
                  decoration: const InputDecoration(labelText: '名稱'),
                ),
                TextField(
                  controller: url,
                  decoration: InputDecoration(
                    labelText: 'URL',
                    helperText: kind == SourceKind.sentinel
                        ? '可用 {date}：…/reports/{date}.json'
                        : null,
                  ),
                ),
                TextField(
                  controller: token,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Token（選填，存在裝置安全儲存區）',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('新增'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || url.text.trim().isEmpty) return;
    final id = 'src-${DateTime.now().microsecondsSinceEpoch}';
    final hasToken = token.text.trim().isNotEmpty;
    if (hasToken) {
      await ref.read(tokenStoreProvider).write(id, token.text.trim());
    }
    await ref.read(signalRepoProvider).saveSources([
      ...all,
      SourceConfig(
        id: id,
        kind: kind,
        label: label.text.trim().isEmpty ? url.text.trim() : label.text.trim(),
        url: url.text.trim(),
        needsToken: hasToken,
      ),
    ]);
    ref.invalidate(sourcesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final w = ref.watch(watchlistProvider).value;
    if (w != null) _load(w);
    final sources = ref.watch(sourcesProvider).value ?? const <SourceConfig>[];
    Widget field(String k, String label, String hint) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        key: Key('wl-$k'),
        controller: _c[k],
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('關注清單', style: Theme.of(context).textTheme.titleMedium),
          field('packages', '套件', 'npm/lodash, openssl, flutter'),
          field('products', '產品', 'geoserver, fortios'),
          field('cwes', 'CWE', 'cwe-79, cwe-918'),
          field('keywords', '關鍵字', 'rce, kubernetes, 台積電'),
          field('muted', '靜音', 'crypto airdrop'),
          Row(
            children: [
              const Text('最低 CVSS'),
              Expanded(
                child: Slider(
                  value: _min,
                  max: 10,
                  divisions: 20,
                  label: _min.toStringAsFixed(1),
                  onChanged: (v) => setState(() => _min = v),
                ),
              ),
            ],
          ),
          FilledButton(
            key: const Key('save-watchlist'),
            onPressed: _save,
            child: const Text('儲存關注清單'),
          ),
          const Divider(height: 32),
          Row(
            children: [
              Expanded(
                child: Text(
                  '來源',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: '新增來源',
                icon: const Icon(Icons.add),
                onPressed: () => _addSource(sources),
              ),
            ],
          ),
          for (final s in sources)
            SwitchListTile(
              title: Text(s.label),
              subtitle: Text(
                '${s.kind.name} · ${s.url}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              value: s.enabled,
              onChanged: (v) => _toggle(sources, s, v),
            ),
          const SizedBox(height: 8),
          Text(
            'NVD 需要綁定申請者的 API 金鑰，不能放進 App。請用 vuln-sentinel 在伺服器端收集，再把每日報告 JSON 加為來源。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
