import 'dart:math' as math;

/// Türkçe için hoşgörülü metin eşleştirme.
/// Çocukların söylediği cümleler ve ses tanımanın yazdığı metin hep biraz farklı gelir;
/// bu sınıf büyük/küçük harf, Türkçe karakter, noktalama ve ek farklarını tolere eder.
class TextMatcher {
  static const _fold = {
    'ç': 'c', 'ğ': 'g', 'ı': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u',
    'â': 'a', 'î': 'i', 'û': 'u', 'é': 'e',
  };

  /// Türkçe kurallarına göre küçük harfe çevirir (İ→i, I→ı).
  static String trLower(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  /// Karşılaştırma için sadeleştirilmiş metin: küçük harf, Türkçe karakterler katlanmış,
  /// noktalama silinmiş, boşluklar tekleştirilmiş.
  static String normalize(String s) {
    final lower = trLower(s);
    final buf = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      final folded = _fold[ch] ?? ch;
      if (RegExp(r'[a-z0-9]').hasMatch(folded)) {
        buf.write(folded);
      } else if (ch == "'" || ch == '’') {
        // "İzcan'ın" → "izcanin"
        continue;
      } else {
        buf.write(' ');
      }
    }
    return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static const _numWords = {
    'sifir': 0, 'bir': 1, 'iki': 2, 'uc': 3, 'dort': 4, 'bes': 5, 'alti': 6, 'yedi': 7,
    'sekiz': 8, 'dokuz': 9, 'on': 10, 'yirmi': 20, 'otuz': 30, 'kirk': 40, 'elli': 50,
    'altmis': 60, 'yetmis': 70, 'seksen': 80, 'doksan': 90, 'yuz': 100,
  };

  /// Cümledeki ilk sayıyı bulur: "7", "on iki", "yirmi beş dakika" → 7, 12, 25. Yoksa null.
  static int? parseNumber(String input) {
    final n = normalize(input);
    final digit = RegExp(r'\d+').firstMatch(n);
    if (digit != null) return int.tryParse(digit.group(0)!);
    int? total;
    var current = 0;
    for (final t in tokens(n)) {
      // "beşi", "onu" gibi ekli hâlleri de tanı
      int? v = _numWords[t];
      if (v == null) {
        for (final w in _numWords.keys) {
          if (w.length >= 3 && t.startsWith(w) && t.length - w.length <= 3) {
            v = _numWords[w];
            break;
          }
        }
      }
      if (v == null) {
        if (total != null) break;
        continue;
      }
      if (v == 100) {
        current = (current == 0 ? 1 : current) * 100;
      } else {
        current += v;
      }
      total = current;
    }
    return total;
  }

  static List<String> tokens(String normalized) =>
      normalized.isEmpty ? const [] : normalized.split(' ');

  /// Aynı anlama gelen sık kelimeler tek biçime çevrilir (karşılaştırmadan önce, iki tarafa da).
  /// Böylece "müziği kapat" ile "şarkıyı durdur", "fıkra" ile "şaka" eşleşir.
  static const Map<String, String> synonyms = {
    'fikra': 'saka', 'fikrasi': 'sakasi', 'espri': 'saka',
    'muzik': 'sarki', 'muzigi': 'sarkiyi', 'muzigin': 'sarkinin', 'muzikler': 'sarkilar',
    'kapat': 'durdur', 'kapatir': 'durdurur', 'sustur': 'durdur', 'kes': 'durdur',
    'isim': 'ad', 'ismin': 'adin', 'ismi': 'adi', 'isminiz': 'adiniz',
    'selamlar': 'selam', 'merhabalar': 'merhaba', 'slm': 'selam', 'mrb': 'merhaba',
    'tesekkurler': 'tesekkur', 'sagol': 'sag', 'sagolun': 'sag', 'olasin': 'ol',
    'hoscakal': 'hosca kal', 'baybay': 'bay bay',
    'mi': 'mi', 'mu': 'mi', 'misin': 'misin', 'musun': 'misin',
  };

  /// Normalize edilmiş metne eş anlamlı dönüşümünü uygular.
  static String canonical(String normalized) {
    if (normalized.isEmpty) return normalized;
    return tokens(normalized).map((t) => synonyms[t] ?? t).join(' ');
  }

  static int levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    var cur = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      cur[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost);
      }
      final t = prev;
      prev = cur;
      cur = t;
    }
    return prev[b.length];
  }

  static double ratio(String a, String b) {
    final m = math.max(a.length, b.length);
    if (m == 0) return 1;
    return 1 - levenshtein(a, b) / m;
  }

  /// Konuşurken söylenen ama anlam taşımayan dolgu sözcükler ("şey", "ııı", "hmm").
  /// Normalize edilmiş hâlleriyle.
  static const Set<String> fillers = {
    'sey', 'seyy', 'ee', 'eee', 'eeee', 'ii', 'iii', 'iiii', 'hm', 'hmm', 'hmmm', 'mm', 'mmm',
    'aa', 'aaa', 'eh', 'ehh', 'ah', 'imm', 'im',
  };

  /// Dolgu sözcükleri çıkarır (geriye bir şey kalmıyorsa metni olduğu gibi bırakır).
  static String dropFillers(String normalized) {
    final t = tokens(normalized);
    final kept = t.where((w) => !fillers.contains(w)).toList();
    return kept.isEmpty ? normalized : kept.join(' ');
  }

  /// Sesçe yakın harfleri birleştirir. Ses tanıma çocukların söylediğini çoğu zaman benzer bir
  /// sesle yazar ("kitap" yerine "gitap", "nasılsın" yerine "nasılsın" ama "zaman" yerine "saman");
  /// bu anahtar o farkları yok sayar. Normalize edilmiş tek kelime alır.
  static String phonetic(String token) {
    const map = {'p': 'b', 't': 'd', 'k': 'g', 'f': 'v', 'z': 's', 'j': 'c', 'w': 'v', 'q': 'g', 'x': 'g'};
    const vowels = 'aeiou';
    final buf = StringBuffer();
    String prev = '';
    for (var i = 0; i < token.length; i++) {
      var ch = token[i];
      ch = map[ch] ?? ch;
      // "ğ" (katlanmış hâliyle g) ünlüler arasında ya da sonda çoğu zaman duyulmaz.
      if (ch == 'g' && i > 0 && vowels.contains(token[i - 1]) &&
          (i == token.length - 1 || vowels.contains(token[i + 1]))) {
        continue;
      }
      // "h" ünlüden sonra çoğu zaman yutulur ("bahçe" / "baçe").
      if (ch == 'h' && i > 0 && vowels.contains(token[i - 1])) continue;
      if (ch == prev) continue; // çift harf
      buf.write(ch);
      prev = ch;
    }
    return buf.toString();
  }

  /// İki kelimenin benzerliği (0..1). Girişteki kelimenin ek almış olmasını tolere eder.
  static double tokenSimilarity(String phraseToken, String inputToken) {
    if (phraseToken == inputToken) return 1;
    if (phraseToken.length >= 3 && inputToken.startsWith(phraseToken)) return 0.9;
    if (inputToken.length >= 4 && phraseToken.startsWith(inputToken)) return 0.8;
    final base = ratio(phraseToken, inputToken);
    if (phraseToken.length < 3 || inputToken.length < 3) return base;
    // Sesçe benzerlik: biraz daha düşük puanla sayılır.
    final pp = phonetic(phraseToken), pi = phonetic(inputToken);
    double ph;
    if (pp == pi) {
      ph = 0.9;
    } else if (pp.length >= 3 && pi.startsWith(pp)) {
      ph = 0.85;
    } else {
      ph = ratio(pp, pi) * 0.9;
    }
    return math.max(base, ph);
  }

  /// Bir girişin bir soru söylenişine ne kadar benzediği (0..1). İkisi de normalize edilmiş olmalı.
  static double similarity(String input, String phrase) {
    if (input.isEmpty || phrase.isEmpty) return 0;
    if (input == phrase) return 1;
    if (input.replaceAll(' ', '') == phrase.replaceAll(' ', '')) return 0.97;

    // Soru, cümlenin içinde aynen geçiyorsa ("izcan sen kimsin" ⊃ "sen kimsin")
    if (' $input '.contains(' $phrase ')) {
      return 0.9 + 0.1 * (phrase.length / input.length);
    }

    final pt = tokens(phrase);
    final it = tokens(input);
    if (pt.isEmpty || it.isEmpty) return 0;

    var total = 0.0;
    var matched = 0;
    for (final p in pt) {
      var best = 0.0;
      for (final t in it) {
        final s = tokenSimilarity(p, t);
        if (s > best) best = s;
      }
      if (best >= 0.65) {
        total += best;
        matched++;
      }
    }
    final coverage = total / pt.length;
    // Girişte sorunun dışında çok fazla kelime varsa puanı biraz düşür.
    final extraFactor = 0.85 + 0.15 * math.min(1.0, matched / it.length);
    final tokenScore = coverage * extraFactor;

    final charScore = ratio(input, phrase);
    return math.max(tokenScore, charScore);
  }

  /// Uyandırma kelimesi geçiyor mu? Geçiyorsa kelime çıkarılmış metni döndürür, geçmiyorsa null.
  static String? stripWakeWord(String rawInput, List<String> wakeWords) {
    // Ham kelimeleri koru (Türkçe harfler kaybolmasın), karşılaştırmayı normalize hâlleriyle yap.
    final raw = rawInput.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final it = raw.map(normalize).toList();
    if (it.every((t) => t.isEmpty)) return null;
    for (final w in wakeWords) {
      final wn = normalize(w).replaceAll(' ', '');
      if (wn.length < 2) continue;
      for (var i = 0; i < it.length; i++) {
        if (it[i].isEmpty) continue;
        // Tek kelime veya ses tanımanın ikiye böldüğü kelime ("iz can")
        for (var span = 1; span <= 2 && i + span <= it.length; span++) {
          final candidate = it.sublist(i, i + span).join();
          final sim = candidate.startsWith(wn) ? 1.0 : ratio(candidate, wn);
          if (sim >= 0.75) {
            final rest = [...raw.sublist(0, i), ...raw.sublist(i + span)].join(' ');
            return rest.replaceAll(RegExp(r'^[\s,.!?;:]+|[\s,.!?;:]+$'), '').trim();
          }
        }
      }
    }
    return null;
  }
}

class QaMatch<T> {
  final T item;
  final double score;
  final String matchedPhrase;
  QaMatch(this.item, this.score, this.matchedPhrase);
}

/// Bir listede en iyi eşleşmeyi bulur.
QaMatch<T>? bestMatch<T>(String rawInput, Iterable<T> items, List<String> Function(T) phrasesOf,
    {double threshold = 0.72}) {
  final input = TextMatcher.canonical(TextMatcher.dropFillers(TextMatcher.normalize(rawInput)));
  if (input.isEmpty) return null;
  QaMatch<T>? best;
  for (final item in items) {
    for (final phrase in phrasesOf(item)) {
      final p = TextMatcher.canonical(TextMatcher.normalize(phrase));
      if (p.isEmpty) continue;
      final s = TextMatcher.similarity(input, p);
      if (best == null || s > best.score) {
        best = QaMatch(item, s, phrase);
      }
    }
  }
  if (best == null || best.score < threshold) return null;
  return best;
}
