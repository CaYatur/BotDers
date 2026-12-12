/// Türkçe metni sesli okunacak hâle getirir: rakamları, saatleri, tarihleri, yüzdeleri ve birkaç
/// yaygın kısaltmayı yazıya çevirir.
///
/// Piper sesleri bunu kendi içinde (eSpeak ile) yapar. Harf okuyan yeni sesler (EMA Lightning,
/// Okur, Ahenk Cep) ise yalnızca harfleri bilir; rakam görünce okumadan geçer. Bu yüzden metin
/// onlara gitmeden önce buradan geçer.
class TurkishText {
  static const _ones = ['', 'bir', 'iki', 'üç', 'dört', 'beş', 'altı', 'yedi', 'sekiz', 'dokuz'];
  static const _tens = ['', 'on', 'yirmi', 'otuz', 'kırk', 'elli', 'altmış', 'yetmiş', 'seksen', 'doksan'];
  static const _scales = ['', 'bin', 'milyon', 'milyar', 'trilyon'];
  static const _months = [
    'ocak', 'şubat', 'mart', 'nisan', 'mayıs', 'haziran',
    'temmuz', 'ağustos', 'eylül', 'ekim', 'kasım', 'aralık',
  ];

  /// Bir tam sayıyı yazıyla verir: 2026 → "iki bin yirmi altı".
  static String number(int n) {
    if (n == 0) return 'sıfır';
    if (n < 0) return 'eksi ${number(-n)}';
    final groups = <int>[];
    var rest = n;
    while (rest > 0) {
      groups.add(rest % 1000);
      rest ~/= 1000;
    }
    if (groups.length > _scales.length) return digits(n.toString());
    final words = <String>[];
    for (var i = groups.length - 1; i >= 0; i--) {
      final g = groups[i];
      if (g == 0) continue;
      // "bin" tek başına söylenir ("bir bin" denmez).
      if (!(i == 1 && g == 1)) words.add(_hundreds(g));
      if (i > 0) words.add(_scales[i]);
    }
    return words.where((w) => w.isNotEmpty).join(' ');
  }

  static String _hundreds(int n) {
    final h = n ~/ 100, t = (n % 100) ~/ 10, o = n % 10;
    final out = <String>[];
    if (h > 0) out.add(h == 1 ? 'yüz' : '${_ones[h]} yüz');
    if (t > 0) out.add(_tens[t]);
    if (o > 0) out.add(_ones[o]);
    return out.join(' ');
  }

  /// Rakamları tek tek okur: "0532" → "sıfır beş üç iki".
  static String digits(String s) =>
      s.split('').where((c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57).map((c) {
        final d = int.parse(c);
        return d == 0 ? 'sıfır' : _ones[d];
      }).join(' ');

  static const _ordinalOf = {
    'bir': 'birinci', 'iki': 'ikinci', 'üç': 'üçüncü', 'dört': 'dördüncü', 'beş': 'beşinci',
    'altı': 'altıncı', 'yedi': 'yedinci', 'sekiz': 'sekizinci', 'dokuz': 'dokuzuncu', 'on': 'onuncu',
    'yirmi': 'yirminci', 'otuz': 'otuzuncu', 'kırk': 'kırkıncı', 'elli': 'ellinci', 'altmış': 'altmışıncı',
    'yetmiş': 'yetmişinci', 'seksen': 'sekseninci', 'doksan': 'doksanıncı', 'yüz': 'yüzüncü',
    'bin': 'bininci', 'milyon': 'milyonuncu', 'milyar': 'milyarıncı', 'trilyon': 'trilyonuncu',
    'sıfır': 'sıfırıncı',
  };

  /// Sıra sayısı: 3 → "üçüncü", 21 → "yirmi birinci".
  static String ordinal(int n) {
    final words = number(n).split(' ');
    words[words.length - 1] = _ordinalOf[words.last] ?? words.last;
    return words.join(' ');
  }

  /// Ondalık kısmı okur: "05" → "sıfır beş", "5" → "beş", "25" → "yirmi beş".
  static String _fraction(String s) {
    final lead = RegExp(r'^0+').stringMatch(s) ?? '';
    final rest = s.substring(lead.length);
    final parts = [for (var i = 0; i < lead.length; i++) 'sıfır'];
    if (rest.isNotEmpty) parts.add(_safeNumber(rest));
    return parts.join(' ');
  }

  static String _safeNumber(String s) {
    if (s.length > 15) return digits(s);
    return number(int.parse(s));
  }

  static final _date = RegExp(r'(?<![\d.])(\d{1,2})[./](\d{1,2})[./](\d{4})(?![\d.]?\d)');
  static final _time = RegExp(r'(?<![\d.,:])([01]?\d|2[0-4])[:.]([0-5]\d)(?![\d]|[.,:]\d)');
  static final _percentBefore = RegExp(r'%\s?(\d+(?:,\d+)?)');
  static final _percentAfter = RegExp(r'(\d+(?:,\d+)?)\s?%');
  static final _ordinal = RegExp(r'(?<![\d.,:])(\d+)\.(?=[ \t]+[^\W\d_])');
  static final _decimal = RegExp(r'(?<![\d.,])(\d+),(\d+)(?![\d,])');
  static final _thousands = RegExp(r'(?<![\d.,])(\d{1,3}(?:\.\d{3})+)(?![\d.]?\d)');
  static final _integer = RegExp(r'\d+');
  static final _degree = RegExp(r'(\d)\s?°\s?C\b');

  static const _abbreviations = {
    'vb.': 've benzeri',
    'vs.': 'vesaire',
    'Dr.': 'doktor',
    'Prof.': 'profesör',
    'Doç.': 'doçent',
    'Öğr.': 'öğretmen',
    'Sn.': 'sayın',
    'TL': 'lira',
    '₺': ' lira',
    '&': ' ve ',
    '+': ' artı ',
    '=': ' eşittir ',
    '°': ' derece',
  };

  /// Metindeki sayıları ve kısaltmaları yazıya çevirir.
  static String normalize(String input) {
    var text = input;
    text = text.replaceAllMapped(_degree, (m) => '${m[1]} derece');
    text = text.replaceAllMapped(_date, (m) {
      final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
      if (d < 1 || d > 31 || mo < 1 || mo > 12) return m[0]!;
      return '${number(d)} ${_months[mo - 1]} ${number(y)}';
    });
    text = text.replaceAllMapped(_time, (m) {
      final h = int.parse(m[1]!), min = m[2]!;
      if (min == '00') return number(h);
      return '${number(h)} ${_fraction(min)}';
    });
    String percent(Match m) {
      final v = m[1]!;
      final parts = v.split(',');
      final whole = _safeNumber(parts[0]);
      return parts.length > 1 ? ' yüzde $whole virgül ${_fraction(parts[1])} ' : ' yüzde $whole ';
    }

    text = text.replaceAllMapped(_percentBefore, percent);
    text = text.replaceAllMapped(_percentAfter, percent);
    text = text.replaceAllMapped(_ordinal, (m) => m[1]!.length > 9 ? m[0]! : ordinal(int.parse(m[1]!)));
    text = text.replaceAllMapped(_thousands, (m) => m[1]!.replaceAll('.', ''));
    text = text.replaceAllMapped(_decimal, (m) => '${_safeNumber(m[1]!)} virgül ${_fraction(m[2]!)}');
    for (final e in _abbreviations.entries) {
      if (e.key.length == 1 || !RegExp(r'^\w').hasMatch(e.key)) {
        text = text.replaceAll(e.key, e.value);
      } else {
        text = text.replaceAll(RegExp('(?<![\\wçğıöşüÇĞİÖŞÜ])${RegExp.escape(e.key)}(?![\\wçğıöşüÇĞİÖŞÜ])'), e.value);
      }
    }
    // Sayının ardından gelen ek: "5'te" → "beş'te"; kesme işaretini olduğu gibi bırakıyoruz.
    text = text.replaceAllMapped(_integer, (m) => ' ${_safeNumber(m[0]!)} ');
    return text.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r" (?=['’,.!?;:])"), '').trim();
  }
}
