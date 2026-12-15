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

  /// İlk harfi Türkçe kurallarına göre büyütür (i→İ, ı→I).
  static String trUpperFirst(String s) {
    if (s.isEmpty) return s;
    final f = s[0];
    final up = f == 'i' ? 'İ' : (f == 'ı' ? 'I' : f.toUpperCase());
    return up + s.substring(1);
  }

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

  // ---------- Hoşgörülü sayı okuma ----------
  //
  // Tek başına söylenen kısa sayıları ses tanıma çoğu zaman başka kelime olarak yazar.
  // Aşağıdaki tablolar Türkçe ses tanıma modelinin (small ve turbo) dört farklı sesle
  // ölçülen gerçek çıktılarından derlendi ("üç" → "dış", "piş", "uç"; "on" → "ban", "tan").
  // Yalnızca bir sayı beklenirken (oyunlarda) ve kısa cevaplarda kullanılır.

  /// Gerçek bir Türkçe kelime olmayan, neredeyse kesin sayı yanlış yazımları.
  static const Map<String, int> _numSure = {
    'sofer': 0, 'sufer': 0, 'sifer': 0, 'sufir': 0, 'zafir': 0, 'sefe': 0, 'sifr': 0,
    'beli': 1, 'biras': 1, 'birr': 1, 'bi': 1,
    'ikk': 2, 'ikki': 2, 'ekki': 2, 'eki': 2, 'ikik': 2, 'kikik': 2, 'itik': 2, 'idik': 2, 'ike': 2,
    'uc': 3, 'ucc': 3, 'us': 3, 'usu': 3, 'ruc': 3, 'rus': 3, 'pis': 3, 'ic': 3,
    'dort': 4, 'dolt': 4, 'dot': 4, 'lert': 4, 'dord': 4, 'dor': 4, 'dorr': 4, 'bot': 4,
    'bes': 5, 'ves': 5, 'las': 5, 'lash': 5, 'wish': 5, 'vis': 5, 'pes': 5,
    'alti': 6, 'alte': 6, 'ate': 6, 'balte': 6, 'altu': 6, 'alta': 6, 'halti': 6, 'kalki': 6,
    'yedi': 7, 'yedik': 7, 'yerik': 7, 'yedii': 7, 'iyedi': 7, 'yeti': 7,
    'sekiz': 8, 'sekir': 8, 'tekiz': 8, 'fikiz': 8, 'sekis': 8, 'tekis': 8, 'sekz': 8,
    'dokuz': 9, 'dokus': 9, 'doks': 9, 'takos': 9, 'zokuz': 9, 'dopuz': 9, 'tokuz': 9, 'dokz': 9,
    'onn': 10, 'pong': 10, 'bong': 10, 'bing': 10, 'ong': 10,
    'yirmi': 20, 'yermi': 20, 'irmi': 20, 'irni': 20, 'yirmii': 20, 'yerimi': 20,
  };

  /// Gerçek bir kelime de olabilen yakın yazımlar: kabul etmeden önce "X mi dedin?" diye sorulur.
  static const Map<String, int> _numAsk = {
    'sefer': 0, 'zafen': 0, 'zafak': 0,
    'bil': 1, 'ber': 1, 'pir': 1, 'bur': 1,
    'peki': 2, 'iti': 2, 'iler': 2,
    'dis': 3, 'des': 3, 'dus': 3, 'dusun': 3, 'bis': 3, 'iz': 3, 'is': 3, 'uz': 3,
    'dert': 4, 'duy': 4,
    'bas': 5, 'das': 5, 'mis': 5,
    'atin': 6, 'alt': 6,
    'yere': 7, 'dedi': 7, 'yedim': 7,
    'an': 10, 'ann': 10, 'ban': 10, 'tan': 10, 'pon': 10, 'bon': 10, 'kon': 10, 'fon': 10,
    'ton': 10, 'don': 10, 'un': 10, 'hon': 10, 'lan': 10, 'bal': 10,
    'yerime': 20, 'yeme': 20,
  };

  /// "On" yerine duyulan önekler: "tanbeş", "kombes", "aniki" → 15, 15, 12.
  static const List<String> _tenPrefixes = [
    'pong', 'bong', 'ban', 'bam', 'tan', 'kon', 'kom', 'pon', 'bon', 'pam', 'tam', 'on', 'an', 'am', 'un', 'o',
  ];

  static const Map<String, int> _baseWords = {
    'sifir': 0, 'bir': 1, 'iki': 2, 'uc': 3, 'dort': 4, 'bes': 5, 'alti': 6, 'yedi': 7,
    'sekiz': 8, 'dokuz': 9, 'on': 10, 'yirmi': 20,
  };

  /// Cevap başındaki boş sözler: "bence üç", "cevap dört", "sanırım beş".
  static const Set<String> _answerLeads = {
    'bence', 'cevap', 'cevabi', 'cevabim', 'sanirim', 'galiba', 'belki', 'yani', 'o', 'sayi', 'sayim',
    'tahminim', 'tahmin', 'diyorum', 'derim', 'evet', 'hmm', 'ben',
  };

  static String _squeeze(String t) => t.replaceAllMapped(RegExp(r'(.)\1{2,}'), (m) => m.group(1)!);

  /// Tek bir kelimeyi hoşgörüyle sayıya çevirir. (değer, emin mi)
  static ({int value, bool sure})? _looseToken(String raw) {
    var t = _squeeze(raw);
    if (t.isEmpty) return null;
    final d = int.tryParse(t);
    if (d != null) return (value: d, sure: true);
    for (final lead in const ['cevap', 'cevab', 'bence']) {
      if (t.length > lead.length + 1 && t.startsWith(lead)) {
        t = t.substring(lead.length);
        break;
      }
    }
    final exact = _baseWords[t] ?? _numWords[t];
    if (exact != null) return (value: exact, sure: true);
    final s = _numSure[t];
    if (s != null) return (value: s, sure: true);
    final a = _numAsk[t];
    if (a != null) return (value: a, sure: false);
    // "on" önekli onlu sayılar: "tanbes", "oniki", "kondort"
    for (final pre in _tenPrefixes) {
      if (t.length > pre.length + 1 && t.startsWith(pre)) {
        final rest = t.substring(pre.length);
        final r = _baseWords[rest] ?? _numSure[rest] ?? _numAsk[rest];
        if (r != null && r >= 1 && r <= 9) {
          return (value: 10 + r, sure: pre == 'on' && _baseWords.containsKey(rest));
        }
      }
    }
    // Son çare: sayı kelimelerine sesçe benzerlik.
    if (t.length >= 4) {
      String? best;
      var bestScore = 0.0;
      for (final w in _baseWords.keys) {
        if (w.length < 3) continue;
        final sc = math.max(ratio(t, w), ratio(phonetic(t), phonetic(w)));
        if (sc > bestScore) {
          bestScore = sc;
          best = w;
        }
      }
      if (best != null && bestScore >= 0.66) return (value: _baseWords[best]!, sure: false);
    }
    return null;
  }

  /// Bir sayı beklenirken duyulanı en yakın sayıya yuvarlar.
  /// Önce [parseNumber] ile kesin okumayı dener; olmazsa ses tanımanın sık yaptığı yanlış
  /// yazımları ve sesçe benzerliği kullanır. [min]/[max] verilirse aralık dışı tahminler atılır.
  /// `sure == false` ise kabul etmeden önce "X mi dedin?" diye sorulmalı.
  /// Uzun cümlelerde (5 kelimeden fazla) yalnızca kesin okuma yapılır.
  static ({int value, bool sure})? parseNumberLoose(String input, {int? min, int? max}) {
    bool inRange(int v) => (min == null || v >= min) && (max == null || v <= max);
    final exact = parseNumber(input);
    final toks = tokens(dropFillers(normalize(input)));
    if (exact != null && (toks.length > 5 || (exact >= 10 && inRange(exact)))) {
      return (value: exact, sure: true);
    }
    if (toks.isEmpty || toks.length > 5) {
      return exact == null ? null : (value: exact, sure: true);
    }
    var kept = toks.where((w) => !_answerLeads.contains(w)).toList();
    if (kept.isEmpty) kept = toks;
    final cands = <({int value, bool sure})>[];
    // İki kelimelik onlu sayılar: "ban beş", "tan bes", "o niki"
    for (var i = 0; i + 1 < toks.length; i++) {
      final a = _looseToken(toks[i]);
      final joined = _looseToken(toks[i] + toks[i + 1]);
      if (joined != null && joined.value > 10 && joined.value < 20) cands.add(joined);
      if (a != null && a.value == 10) {
        final b = _looseToken(toks[i + 1]);
        if (b != null && b.value >= 1 && b.value <= 9) {
          cands.add((value: 10 + b.value, sure: a.sure && b.sure));
        }
      }
      if (a != null && a.value == 20) {
        final b = _looseToken(toks[i + 1]);
        if (b != null && b.value >= 1 && b.value <= 9) {
          cands.add((value: 20 + b.value, sure: a.sure && b.sure));
        }
      }
    }
    // "Tan beş" kesin okumada 5 çıkar; önündeki "tan" aslında "on" olabilir.
    if (exact != null && exact < 10) {
      for (final c in cands) {
        if (c.value == 10 + exact && inRange(c.value)) return (value: c.value, sure: false);
      }
      return (value: exact, sure: true);
    }
    for (final t in kept) {
      final r = _looseToken(t);
      if (r != null) cands.add(r);
    }
    for (final c in cands) {
      if (inRange(c.value)) return c;
    }
    // Kesin okunan ama aralık dışında kalan sayı: yine de onu söyle (çocuk gerçekten demiş olabilir).
    return exact == null ? null : (value: exact, sure: true);
  }

  /// Bir metin cevabının beklenen cevaba benzerliği (0..1). Cümlenin içinde geçmesini,
  /// ekleri ve sesçe yakın yazımları ("balik" / "palık") tolere eder.
  static double answerScore(String input, String answer) {
    final it = tokens(dropFillers(normalize(input)));
    final at = tokens(normalize(answer));
    if (it.isEmpty || at.isEmpty) return 0;
    if (' ${it.join(' ')} '.contains(' ${at.join(' ')} ')) return 1;
    final joinedA = at.join();
    var best = 0.0;
    // Cevap kadar uzun her pencereyi dene (bir kelime fazlası/eksiği de).
    for (var len = math.max(1, at.length - 1); len <= at.length + 1; len++) {
      for (var i = 0; i + len <= it.length; i++) {
        final w = it.sublist(i, i + len);
        double sc;
        if (len == at.length) {
          var sum = 0.0;
          for (var k = 0; k < len; k++) {
            sum += tokenSimilarity(at[k], w[k]);
          }
          sc = sum / len;
        } else {
          sc = tokenSimilarity(joinedA, w.join()) * 0.95;
        }
        if (sc > best) best = sc;
      }
    }
    return best;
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

  /// Ses tanımanın sık söylenen sözleri yanlış yazdığı hâller → doğru söz.
  /// Gerçek seslerle (dört ses, iki hız, iki ses perdesi) Whisper'ın yazdıkları ölçülerek çıkarıldı.
  /// Anahtarlar normalize edilmiş (Türkçe harfler katlanmış) tam kelime veya kelime öbeğidir.
  /// Gerçek bir anlamı olan ve başka yerde geçebilecek kelimeler bilerek eklenmedi.
  static const Map<String, String> heardFixes = {
    // merhaba / selam / günaydın
    'marhaba': 'merhaba', 'bayik haba': 'merhaba', 'baytara bak': 'merhaba', 'mehaba': 'merhaba',
    'teylan': 'selam', 'ceylam': 'selam', 'tezam': 'selam', 'seydan': 'selam',
    'selamin': 'selam', 'eylam': 'selam',
    'united': 'gunaydin', 'uniden': 'gunaydin', 'yunaydan': 'gunaydin', 'yunaydin': 'gunaydin',
    'gulaydin': 'gunaydin', 'binaydan': 'gunaydin', 'binaydin': 'gunaydin', 'binay dom': 'gunaydin',
    'gunaydan': 'gunaydin', 'guneydin': 'gunaydin',
    // nasılsın
    'basinsin': 'nasilsin', 'basilsin': 'nasilsin', 'basirsin': 'nasilsin', 'masulsun': 'nasilsin',
    'masalsin': 'nasilsin', 'nasisin': 'nasilsin', 'nasisi': 'nasilsin', 'aslizin': 'nasilsin',
    
    'izcanlisizsin': 'izcan nasilsin', 'biz canli asilsin': 'izcan nasilsin',
    // ben de iyiyim / kötüyüm
    'bendeyim': 'ben de iyiyim', 'bende iyiyin': 'ben de iyiyim',
    'ben de iyiyin': 'ben de iyiyim', 'ben de yiyeyim': 'ben de iyiyim', 'bende yiyeyim': 'ben de iyiyim',
    'iyiyin': 'iyiyim', 'iyim': 'iyiyim',
    'cok piin': 'cok iyiyim',
    'kucum': 'kotuyum', 'kotum': 'kotuyum', 'katiym': 'kotuyum', 'tocayim': 'kotuyum',
    'dertum': 'kotuyum', 'tertume': 'kotuyum', 'docyeyim': 'kotuyum', 'doceyim': 'kotuyum',
    'kotiyim': 'kotuyum', 'kotuym': 'kotuyum',
    // teşekkür
    'desekurler': 'tesekkur', 'desekkurler': 'tesekkur', 'tesekurler': 'tesekkur', 'tesekur': 'tesekkur',
    'saor': 'sag ol',
    // vedalaşma
    'pascakal': 'hosca kal', 'ussakal': 'hosca kal', 'busakal': 'hosca kal', 'hoscakal': 'hosca kal',
    'hosakal': 'hosca kal',
    'dugune gule': 'gule gule', 'bile gule': 'gule gule', 'bize golu': 'gule gule', 'gule gul': 'gule gule',
    'gelisiyoruz': 'gorusuruz', 'deresecegiz': 'gorusuruz', 'gorusuruzz': 'gorusuruz', 'gorusuz': 'gorusuruz',
    // tanışma
    'hadi nert': 'adin ne', 'badim ne': 'adin ne', 'odumle': 'adin ne', 'kidimna': 'adin ne',
    'tanki misin': 'sen kimsin', 'tanken sin': 'sen kimsin', 'tankensin': 'sen kimsin',
    'fankinsin': 'sen kimsin', 'sen kimisin': 'sen kimsin',
    // istekler
    'sakayat': 'saka yap', 'cakayap': 'saka yap', 'caka yap': 'saka yap', 'cakayim': 'saka yap', 
    'sarka soyle': 'sarki soyle', 'carki soyle': 'sarki soyle', 'sarki soyde': 'sarki soyle',
    'uyun oynayalim': 'oyun oynayalim', 'uyum oynayalim': 'oyun oynayalim',
    'duyum oynayalim': 'oyun oynayalim', 'boyun oynayalim': 'oyun oynayalim', 'oyun oynam': 'oyun oynayalim',
    'cikildim': 'sikildim', 'sitirdim': 'sikildim', 'siperdum': 'sikildim', 'sipildim': 'sikildim',
    'sepeldim': 'sikildim', 'sikirdim': 'sikildim',
    'elar yapabilirsin': 'neler yapabilirsin', 'ne ver yapabilirsin': 'neler yapabilirsin',
    
  };

  /// Yalnızca cümlenin tamamı buysa düzeltilenler (başka cümlelerde gerçek anlamı olabilir).
  static const Map<String, String> heardFixesWhole = {
    'hadi ne': 'adin ne', 'kadin ne': 'adin ne', 'adi net': 'adin ne',
    'mesela sen': 'nasilsin', 'ne size sen': 'nasilsin', 'dasiz seni': 'nasilsin', 'da s el sen': 'nasilsin',
    'mesela': 'nasilsin',
    'saka ya': 'saka yap', 'cakaya': 'saka yap', 'cakal ya': 'saka yap',
    'bende iyi': 'ben de iyiyim', 'ben deyim': 'ben de iyiyim', 'ben de iyi': 'ben de iyiyim',
    'beni seviyorum': 'seni seviyorum',
    'telem': 'selam', 'selan': 'selam', 'iyin': 'iyiyim', 'yiyin': 'iyiyim',
  };

  static final List<MapEntry<RegExp, String>> _heardFixRules = [
    for (final e in (heardFixes.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length))))
      MapEntry(RegExp('(?<![a-z0-9])${RegExp.escape(e.key)}(?![a-z0-9])'), e.value),
  ];

  /// Normalize edilmiş metinde bilinen yanlış duyulmaları düzeltir (önce uzun öbekler).
  /// [extra]: profilde düzenlenen "yanlış = doğru" satırları.
  static String fixHeard(String normalized, {List<String> extra = const []}) {
    if (normalized.isEmpty) return normalized;
    final whole = heardFixesWhole[normalized];
    if (whole != null) return whole;
    var s = ' $normalized ';
    for (final line in extra) {
      final i = line.indexOf('=');
      if (i <= 0) continue;
      final wrong = normalize(line.substring(0, i));
      final right = normalize(line.substring(i + 1));
      if (wrong.isEmpty || right.isEmpty) continue;
      s = s.replaceAll(' $wrong ', ' $right ');
    }
    for (final r in _heardFixRules) {
      s = s.replaceAll(r.key, r.value);
    }
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Normalize edilmiş metne yanlış duyulma düzeltmesini ve eş anlamlı dönüşümünü uygular.
  static String canonical(String normalized) {
    if (normalized.isEmpty) return normalized;
    return tokens(fixHeard(normalized)).map((t) => synonyms[t] ?? t).join(' ');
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
    // Bütün cümlenin sesçe benzerliği: ses tanıma kelimeleri yanlış yerden bölse ya da
    // birleştirse de ("mera ba", "bende iyiyim", "teşekürler") en yakın söze yuvarlanır.
    final ji = input.replaceAll(' ', ''), jp = phrase.replaceAll(' ', '');
    final phoneScore = (ji.length >= 4 && jp.length >= 4) ? ratio(phonetic(ji), phonetic(jp)) * 0.93 : 0.0;
    return math.max(math.max(tokenScore, charScore), phoneScore);
  }

  /// Uyandırma kelimesi geçiyor mu? Geçiyorsa kelime çıkarılmış metni döndürür, geçmiyorsa null.
  static String? stripWakeWord(String rawInput, List<String> wakeWords,
          {List<String> aliases = const []}) =>
      findWakeWord(rawInput, wakeWords, aliases: aliases)?.rest;

  /// Cümlede robotun adını arar. Ses tanıma adı çoğu zaman biraz farklı yazar
  /// ("İzcan" → "biz can", "Tezcan", "İzcat", "İzca", "İzcan'ı"); bu farklar tolere edilir.
  /// [aliases] ses tanımanın sık yazdığı yanlış hâllerdir ve yalnızca cümlenin başında
  /// (ilk iki kelime) aranır. Bulunursa adın kendisi çıkarılmış cümleyi ve duyulan hâli döner.
  static ({String rest, String heard})? findWakeWord(String rawInput, List<String> wakeWords,
      {List<String> aliases = const []}) {
    // Ham kelimeleri koru (Türkçe harfler kaybolmasın), karşılaştırmayı normalize hâlleriyle yap.
    final raw = rawInput.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final it = raw.map(normalize).toList();
    if (it.every((t) => t.isEmpty)) return null;

    ({String rest, String heard}) cut(int i, int span) {
      final rest = [...raw.sublist(0, i), ...raw.sublist(i + span)].join(' ');
      return (
        rest: rest.replaceAll(RegExp(r'^[\s,.!?;:]+|[\s,.!?;:]+$'), '').trim(),
        heard: raw.sublist(i, i + span).join(' '),
      );
    }

    // 1) Adın kendisi (ve ses tanımanın ona çok yakın yazdığı hâller), cümlenin her yerinde.
    for (final w in wakeWords) {
      final wn = normalize(w).replaceAll(' ', '');
      if (wn.length < 2) continue;
      for (var i = 0; i < it.length; i++) {
        if (it[i].isEmpty) continue;
        final edge = i <= 1 || i == it.length - 1;
        // Tek kelime veya ses tanımanın ikiye böldüğü kelime ("iz can", "biz can")
        for (var span = 1; span <= 2 && i + span <= it.length; span++) {
          if (span == 2 && it[i + 1].isEmpty) continue;
          final candidate = it.sublist(i, i + span).join();
          if (_nameLike(candidate, wn, edge: edge)) return cut(i, span);
        }
      }
    }

    // 2) Ses tanımanın sık yaptığı yanlış yazımlar: yalnızca cümlenin başında.
    for (final a in aliases) {
      final an = normalize(a);
      if (an.isEmpty) continue;
      final at = an.split(' ');
      final joined = an.replaceAll(' ', '');
      for (var i = 0; i <= 1 && i < it.length; i++) {
        // Kısa takma adlar ("can") yalnızca ilk kelime olabilir.
        if (i > 0 && joined.length < 4) continue;
        if (i + at.length <= it.length && it.sublist(i, i + at.length).join(' ') == an) {
          return cut(i, at.length);
        }
        if (at.length == 2 && it[i] == joined) return cut(i, 1);
        // "İzle'yi" gibi ek almış hâller
        if (at.length == 1 && joined.length >= 4 && it[i].startsWith(joined) &&
            it[i].length - joined.length <= 3) {
          return cut(i, 1);
        }
      }
    }
    return null;
  }

  /// Bir kelimenin (veya iki kelimenin birleşiminin) robotun adı sayılıp sayılmayacağı.
  /// [edge] kelime cümlenin başında ya da sonundaysa daha hoşgörülü davranılır.
  static bool _nameLike(String candidate, String name, {required bool edge}) {
    if (candidate.isEmpty) return false;
    // Adın kendisi veya ek almış hâli: "izcan", "izcanı", "izcanin"
    if (candidate.startsWith(name)) return candidate.length - name.length <= 4 || name.length >= 5;
    if (ratio(candidate, name) >= 0.75) return true;
    if (name.length < 4) return false;
    // Sesçe aynı: "izjan", "iscan"
    if (phonetic(candidate) == phonetic(name)) return true;
    if (!edge) return false;
    // Sonu kesilmiş: "izca", "izcan" → en fazla bir harf eksik
    if (candidate.length >= 4 && name.startsWith(candidate) && name.length - candidate.length <= 1) {
      return true;
    }
    // Başa harf eklenmiş: "tezcan", "bizcan", "heizcan", "nezcan"
    for (var k = 1; k <= 2 && candidate.length - k >= name.length - 1; k++) {
      final tail = candidate.substring(k);
      if (tail.startsWith(name) || ratio(tail, name) >= 0.8) return true;
    }
    return false;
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
      final p = TextMatcher.canonical(TextMatcher.dropFillers(TextMatcher.normalize(phrase)));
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
