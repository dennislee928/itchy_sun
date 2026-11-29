const _digits = {
  '零': 0,
  '〇': 0,
  '一': 1,
  '壹': 1,
  '二': 2,
  '兩': 2,
  '两': 2,
  '三': 3,
  '四': 4,
  '五': 5,
  '六': 6,
  '七': 7,
  '八': 8,
  '九': 9,
};

/// Parses Arabic digits or Chinese numerals in 0..999 ("十二", "二十五",
/// "一百二", "15"). Returns null when [s] is not a number.
int? parseZhNumber(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  final arabic = int.tryParse(t);
  if (arabic != null) return arabic;

  var total = 0;
  var current = 0;
  var sawAny = false;
  int? lastUnit;
  var zeroAfterUnit = false;
  for (final ch in t.split('')) {
    if (_digits.containsKey(ch)) {
      current = _digits[ch]!;
      if (current == 0 && lastUnit != null) zeroAfterUnit = true;
      sawAny = true;
    } else if (ch == '十') {
      total += (current == 0 ? 1 : current) * 10;
      current = 0;
      lastUnit = 10;
      sawAny = true;
    } else if (ch == '百') {
      total += (current == 0 ? 1 : current) * 100;
      current = 0;
      lastUnit = 100;
      sawAny = true;
    } else {
      return null;
    }
  }
  if (!sawAny) return null;
  // "一百二" means 120: a trailing digit after 百 is tens.
  if (lastUnit == 100 && current > 0 && !zeroAfterUnit) {
    return total + current * 10;
  }
  return total + current;
}

/// Number pattern matching Arabic or Chinese numerals.
const numberPattern = r'(\d+(?:\.\d+)?|[零〇一二兩两三四五六七八九十百]+)';

double? parseNumber(String s) =>
    double.tryParse(s) ?? parseZhNumber(s)?.toDouble();
