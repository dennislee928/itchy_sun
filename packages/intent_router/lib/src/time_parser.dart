import 'numerals.dart';

/// Extracts a due time from zh-TW/English phrases relative to [now].
///
/// Supported: 今天/明天/後天/今晚, 早上/上午/中午/下午/晚上 + N點(半/N分),
/// N分鐘後 / N小時後, "tomorrow", "tonight", "at 5pm", "at 17:30",
/// "in 10 minutes/hours". Returns null when nothing is recognised.
///
/// With [requireTime], a day word alone ("今天") is not enough.
DateTime? parseDue(String text, DateTime now, {bool requireTime = false}) {
  final t = text.toLowerCase();

  final rel =
      RegExp('$numberPattern\\s*(分鐘|分|小時|個小時)後').firstMatch(t) ??
      RegExp(r'in\s+(\d+)\s*(minutes?|mins?|hours?|hrs?)').firstMatch(t);
  if (rel != null) {
    final n = parseNumber(rel.group(1)!)!.round();
    final unit = rel.group(2)!;
    final isHour = unit.contains('時') || unit.startsWith('h');
    return now.add(isHour ? Duration(hours: n) : Duration(minutes: n));
  }

  var dayOffset = 0;
  var hasDay = false;
  if (t.contains('後天') || t.contains('day after tomorrow')) {
    dayOffset = 2;
    hasDay = true;
  } else if (t.contains('明天') || t.contains('明早') || t.contains('tomorrow')) {
    dayOffset = 1;
    hasDay = true;
  } else if (t.contains('今天') ||
      t.contains('今晚') ||
      t.contains('today') ||
      t.contains('tonight')) {
    hasDay = true;
  }

  int? hour;
  var minute = 0;
  final zh = RegExp(
    '$numberPattern\\s*[點点:：]\\s*(半|$numberPattern\\s*分?)?',
  ).firstMatch(t);
  final en =
      RegExp(r'at\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)?').firstMatch(t) ??
      RegExp(r'(\d{1,2})(?::(\d{2}))?\s*(am|pm)').firstMatch(t);
  if (zh != null) {
    hour = parseNumber(zh.group(1)!)?.round();
    final m = zh.group(2);
    if (m == '半') {
      minute = 30;
    } else if (m != null && zh.group(3) != null) {
      minute = parseNumber(zh.group(3)!)?.round() ?? 0;
    }
  } else if (en != null) {
    hour = int.parse(en.group(1)!);
    minute = int.tryParse(en.group(2) ?? '') ?? 0;
    final ampm = en.group(3);
    if (ampm == 'pm' && hour < 12) hour += 12;
    if (ampm == 'am' && hour == 12) hour = 0;
  }

  final pm =
      t.contains('下午') ||
      t.contains('晚上') ||
      t.contains('今晚') ||
      t.contains('tonight');
  final noon = t.contains('中午');
  if (hour != null) {
    if (pm && hour < 12) hour += 12;
    if (noon && hour < 6) hour += 12;
  } else if (hasDay && !requireTime) {
    // Day without a time: sensible defaults.
    if (t.contains('今晚') || t.contains('tonight') || t.contains('晚上')) {
      hour = 21;
    } else if (t.contains('早') || t.contains('上午') || t.contains('morning')) {
      hour = 8;
    } else if (noon) {
      hour = 12;
    } else if (t.contains('下午')) {
      hour = 15;
    } else {
      hour = 9;
    }
  }

  if (hour == null || hour > 23 || minute > 59) return null;
  var due = DateTime(now.year, now.month, now.day + dayOffset, hour, minute);
  // A bare time already passed today means the next occurrence.
  if (!hasDay && !due.isAfter(now)) due = due.add(const Duration(days: 1));
  return due;
}
