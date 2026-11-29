/// A notification the app wants delivered at [at].
class PlannedNote {
  const PlannedNote({
    required this.key,
    required this.at,
    required this.title,
    this.body = '',
    this.payload,
  });

  /// Stable app-level key ("srs-batch", "reminder:abc"); mapped to an int id.
  final String key;
  final DateTime at;
  final String title;
  final String body;
  final String? payload;

  int get id => stableNotificationId(key);

  @override
  String toString() => 'PlannedNote($key @ $at: $title)';
}

/// Do-not-disturb window in local hours, e.g. 23 → 7. May wrap midnight.
class QuietHours {
  const QuietHours(this.startHour, this.endHour)
    : assert(startHour >= 0 && startHour < 24),
      assert(endHour >= 0 && endHour < 24);

  static const none = QuietHours(0, 0);

  final int startHour;
  final int endHour;

  bool contains(DateTime t) {
    if (startHour == endHour) return false;
    final h = t.hour;
    return startHour < endHour
        ? h >= startHour && h < endHour
        : h >= startHour || h < endHour;
  }

  /// Moves [t] to the end of the quiet window if it falls inside it.
  DateTime shift(DateTime t) {
    if (!contains(t)) return t;
    var end = DateTime(t.year, t.month, t.day, endHour);
    if (!end.isAfter(t)) end = end.add(const Duration(days: 1));
    return end;
  }
}

/// Shifts notes out of quiet hours, drops past ones, and (optionally)
/// coalesces notes sharing a [groupOf] key that land within [window] of each
/// other into a single summary note.
List<PlannedNote> planNotes(
  Iterable<PlannedNote> notes, {
  required DateTime now,
  QuietHours quiet = QuietHours.none,
  String? Function(PlannedNote)? groupOf,
  Duration window = const Duration(minutes: 30),
  String Function(String group, List<PlannedNote> members)? summarize,
}) {
  final shifted = [
    for (final n in notes)
      if (n.at.isAfter(now) || n.at.isAtSameMomentAs(now))
        PlannedNote(
          key: n.key,
          at: quiet.shift(n.at),
          title: n.title,
          body: n.body,
          payload: n.payload,
        ),
  ]..sort((a, b) => a.at.compareTo(b.at));

  if (groupOf == null) return shifted;

  final out = <PlannedNote>[];
  final open = <String, List<PlannedNote>>{};
  void flush(String g) {
    final members = open.remove(g)!;
    if (members.length == 1) {
      out.add(members.single);
    } else {
      out.add(
        PlannedNote(
          key: '$g@${members.first.at.millisecondsSinceEpoch}',
          at: members.first.at,
          title: summarize?.call(g, members) ?? '${members.length} items due',
          body: members.map((m) => m.title).take(3).join(' · '),
          payload: g,
        ),
      );
    }
  }

  for (final n in shifted) {
    final g = groupOf(n);
    if (g == null) {
      out.add(n);
      continue;
    }
    final bucket = open[g];
    if (bucket != null && n.at.difference(bucket.first.at) > window) flush(g);
    (open[g] ??= []).add(n);
  }
  for (final g in open.keys.toList()) {
    flush(g);
  }
  return out..sort((a, b) => a.at.compareTo(b.at));
}

/// Positive 31-bit FNV-1a hash: the plugin needs Android-safe int ids.
int stableNotificationId(String key) {
  var h = 0x811c9dc5;
  for (final c in key.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}
