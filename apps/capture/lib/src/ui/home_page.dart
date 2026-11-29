import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/capture_entry.dart';
import '../providers.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submitTyped() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    final e = await ref
        .read(repoProvider)
        .captureText(t, mode: CaptureMode.manual, source: CaptureSource.typed);
    _text.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('→ ${e.kind.name}: ${e.text}')));
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(entriesProvider).value ?? const [];
    final pending = entries.where((e) => e.needsReview).length;
    final caps = ref.watch(capsProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('無螢幕快記')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _ModeTile(
            icon: Icons.directions_bike,
            title: '騎車快記',
            subtitle: '點一下螢幕或藍牙遙控器說話',
            onTap: () => context.go('/capture/ride'),
          ),
          _ModeTile(
            icon: Icons.fitness_center,
            title: '訓練組數',
            subtitle: '按一下 = 一組，長按 = 下一個動作',
            onTap: () => context.go('/workout'),
          ),
          _ModeTile(
            icon: Icons.bedtime,
            title: '睡前卸載',
            subtitle: '全黑螢幕，無藍光，只用聲音',
            onTap: () => context.go('/capture/night'),
          ),
          _ModeTile(
            icon: Icons.inbox,
            title: '晨間回顧',
            subtitle: pending == 0 ? '全部已分類' : '$pending 則待確認',
            onTap: () => context.go('/review'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            decoration: InputDecoration(
              labelText: '打字快記',
              hintText: '提醒我明天八點繳費',
              suffixIcon: IconButton(
                icon: const Icon(Icons.send),
                onPressed: _submitTyped,
              ),
            ),
            onSubmitted: (_) => _submitTyped(),
          ),
          if (caps != null) ...[
            const SizedBox(height: 16),
            Text(
              '${caps.platform} ${caps.osVersion} · 裝置端語音辨識：${caps.onDeviceSpeech ? '可用' : '不可用'}'
              '${caps.appIntents ? ' · 動作按鈕/捷徑' : ''}${caps.quickSettingsTile ? ' · 快速設定磚' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (entries.isEmpty)
            const EmptyState(icon: Icons.mic_none, message: '還沒有任何快記'),
        ],
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      onTap: onTap,
    ),
  );
}
