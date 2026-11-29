import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:srs/srs.dart';

import '../providers.dart';

class ReviewPage extends ConsumerStatefulWidget {
  const ReviewPage({super.key});

  @override
  ConsumerState<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<ReviewPage> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(cardsProvider).value ?? const <StudyItem>[];
    final engine = ref.watch(engineProvider);
    final queue = engine.queue(cards);
    final next = engine.nextDue(cards);
    return Scaffold(
      appBar: AppBar(title: Text('複習 ${queue.length}')),
      body: queue.isEmpty
          ? EmptyState(
              icon: Icons.task_alt,
              message: cards.isEmpty
                  ? '從訊號加入卡片，或在「弱點」新增筆記卡'
                  : '今天的複習完成了\n下一張：${next?.toLocal().toString().substring(0, 16) ?? '-'}',
            )
          : _CardView(
              card: queue.first,
              revealed: _revealed,
              onReveal: () => setState(() => _revealed = true),
              onRate: (r) async {
                await ref.read(studyRepoProvider).review(queue.first, r);
                setState(() => _revealed = false);
              },
            ),
    );
  }
}

class _CardView extends StatelessWidget {
  const _CardView({
    required this.card,
    required this.revealed,
    required this.onReveal,
    required this.onRate,
  });
  final StudyItem card;
  final bool revealed;
  final VoidCallback onReveal;
  final ValueChanged<Rating> onRate;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (card.lapses > 0)
            Text('忘記過 ${card.lapses} 次', style: t.labelMedium),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card.front, style: t.titleLarge),
                  if (revealed) ...[
                    const Divider(height: 32),
                    SelectableText(card.back),
                  ],
                ],
              ),
            ),
          ),
          if (!revealed)
            FilledButton(onPressed: onReveal, child: const Text('顯示答案'))
          else
            Row(
              children: [
                for (final (r, label) in [
                  (Rating.again, '忘了'),
                  (Rating.hard, '困難'),
                  (Rating.good, '記得'),
                  (Rating.easy, '簡單'),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilledButton.tonal(
                        onPressed: () => onRate(r),
                        child: Text(label),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
