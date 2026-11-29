import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:srs/srs.dart';

import '../providers.dart';

/// Cards forgotten repeatedly, plus quick note-card creation.
class WeakPage extends ConsumerWidget {
  const WeakPage({super.key});

  Future<void> _addNote(BuildContext context, WidgetRef ref) async {
    final front = TextEditingController();
    final back = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('新增筆記卡'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: front,
              decoration: const InputDecoration(labelText: '問題'),
            ),
            TextField(
              controller: back,
              decoration: const InputDecoration(labelText: '答案'),
              maxLines: 3,
            ),
          ],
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
    );
    if (ok == true && front.text.trim().isNotEmpty) {
      await ref
          .read(studyRepoProvider)
          .addNote(front.text.trim(), back.text.trim());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(cardsProvider).value ?? const <StudyItem>[];
    final engine = ref.watch(engineProvider);
    final weak = engine.weakSpots(cards, minLapses: 1);
    return Scaffold(
      appBar: AppBar(title: const Text('弱點')),
      floatingActionButton: FloatingActionButton(
        tooltip: '新增筆記卡',
        onPressed: () => _addNote(context, ref),
        child: const Icon(Icons.add),
      ),
      body: weak.isEmpty
          ? const EmptyState(
              icon: Icons.psychology,
              message: '還沒有弱點：忘記過的卡片會出現在這裡',
            )
          : ListView(
              children: [
                for (final c in weak)
                  ListTile(
                    title: Text(c.front.split('\n').take(2).join(' · ')),
                    subtitle: Text(
                      '忘記 ${c.lapses} 次 · 複習 ${c.reviews} 次 · 下次 ${c.due.toLocal().toString().substring(5, 16)}',
                    ),
                    trailing: Text(engine.weakness(c).toStringAsFixed(1)),
                  ),
              ],
            ),
    );
  }
}
