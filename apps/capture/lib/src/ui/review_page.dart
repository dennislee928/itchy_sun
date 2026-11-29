import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intent_router/intent_router.dart';

import '../domain/capture_entry.dart';
import '../domain/confirmation.dart';
import '../providers.dart';

/// Morning review: confirm low-confidence routing, tick off, delete.
class ReviewPage extends ConsumerWidget {
  const ReviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(entriesProvider).value ?? const <CaptureEntry>[];
    final open = entries.where((e) => !e.done).toList()
      ..sort((a, b) {
        if (a.needsReview != b.needsReview) return a.needsReview ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });
    final repo = ref.read(repoProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('晨間回顧'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: open.isEmpty
          ? const EmptyState(
              icon: Icons.check_circle_outline,
              message: '沒有待處理的快記',
            )
          : ListView.builder(
              itemCount: open.length,
              itemBuilder: (context, i) {
                final e = open[i];
                return Dismissible(
                  key: ValueKey(e.id),
                  onDismissed: (_) => repo.delete(e),
                  background: const ColoredBox(color: Colors.redAccent),
                  child: ListTile(
                    leading: Checkbox(
                      value: e.done,
                      onChanged: (v) => repo.setDone(e, v ?? false),
                    ),
                    title: Text(e.text),
                    subtitle: Text(
                      [
                        _time(e.createdAt),
                        e.mode.name,
                        if (e.due != null) '⏰ ${_time(e.due!)}',
                        if (e.needsReview) '需確認',
                      ].join(' · '),
                    ),
                    trailing: PopupMenuButton<IntentKind>(
                      initialValue: e.kind,
                      onSelected: (k) => repo.reclassify(e, k),
                      itemBuilder: (_) => [
                        for (final k in IntentKind.values)
                          PopupMenuItem(value: k, child: Text(kindLabel(k))),
                      ],
                      child: Chip(label: Text(kindLabel(e.kind))),
                    ),
                  ),
                );
              },
            ),
    );
  }

  static String _time(DateTime t) =>
      '${t.month}/${t.day} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
