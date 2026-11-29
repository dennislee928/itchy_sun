import 'package:intent_router/intent_router.dart';

import 'capture_entry.dart';

const _kindZh = {
  IntentKind.reminder: '提醒',
  IntentKind.todo: '待辦',
  IntentKind.workout: '訓練',
  IntentKind.idea: '點子',
  IntentKind.journal: '日記',
  IntentKind.inbox: '收件匣',
};

String kindLabel(IntentKind k) => _kindZh[k]!;

/// Short spoken confirmation. Night mode stays minimal to avoid waking up;
/// ride mode repeats the key detail so the rider can catch mistakes.
String confirmationFor(CaptureEntry e) {
  final label = kindLabel(e.kind);
  if (e.mode == CaptureMode.night) return '好';
  final due = e.due;
  if (due != null) {
    final hh = due.hour.toString().padLeft(2, '0');
    final mm = due.minute.toString().padLeft(2, '0');
    final day = _dayWord(e.createdAt, due);
    return '已記$label，$day$hh點$mm分';
  }
  if (e.mode == CaptureMode.ride) {
    final head = e.text.runes.length > 12
        ? '${String.fromCharCodes(e.text.runes.take(12))}…'
        : e.text;
    return '已記$label：$head';
  }
  return '已記$label';
}

String _dayWord(DateTime from, DateTime to) {
  final a = DateTime(from.year, from.month, from.day);
  final b = DateTime(to.year, to.month, to.day);
  return switch (b.difference(a).inDays) {
    0 => '今天',
    1 => '明天',
    2 => '後天',
    _ => '${to.month}月${to.day}日',
  };
}
