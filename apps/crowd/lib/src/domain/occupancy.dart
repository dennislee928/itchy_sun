/// Live count for one area (gym, pool…) of a venue.
class AreaCount {
  const AreaCount(this.area, this.count, this.capacity);
  final String area;
  final int count;
  final int capacity;
  double get ratio => capacity == 0 ? 0 : count / capacity;

  Map<String, Object?> toJson() => {
    'area': area,
    'count': count,
    'capacity': capacity,
  };
  factory AreaCount.fromJson(Map<String, Object?> j) => AreaCount(
    j['area']! as String,
    (j['count']! as num).toInt(),
    (j['capacity']! as num).toInt(),
  );

  @override
  bool operator ==(Object other) =>
      other is AreaCount &&
      other.area == area &&
      other.count == count &&
      other.capacity == capacity;
  @override
  int get hashCode => Object.hash(area, count, capacity);
}

final _re = RegExp(
  r'(健身房|游泳池|體適能中心|飛輪教室|溜冰場)\s*[:：]?\s*(\d{1,4})\s*人\s*[/／]\s*容[留納纳]\s*(\d{1,4})\s*人',
);

/// Same algorithm as edge-proxy `parseOccupancy` (tag-strip, then match).
List<AreaCount> parseOccupancy(String html) {
  final text = html
      .replaceAll(
        RegExp(r'<script[\s\S]*?</script>', caseSensitive: false),
        ' ',
      )
      .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  final out = <AreaCount>[];
  final seen = <String>{};
  for (final m in _re.allMatches(text)) {
    final area = m.group(1)!;
    if (!seen.add(area)) continue;
    final c = int.parse(m.group(2)!);
    final cap = int.parse(m.group(3)!);
    if (cap > 0 && c <= cap * 2) out.add(AreaCount(area, c, cap));
  }
  return out;
}
