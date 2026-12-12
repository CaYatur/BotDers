import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'ort/ort.dart';
import 'tr_text.dart';

/// Tiny-Voca'nın okuduğu ses birimleri (fonemler) ve vurgu.
///
/// Model eğitilirken metin eSpeak NG'nin Türkçe sesiyle IPA'ya çevrilmiş. eSpeak'in bu işlevi
/// sherpa kütüphanesinden dışarı açılmadığı için aynı işi kurallarla yapıyoruz. Türkçe yazıldığı
/// gibi okunduğundan kurallar kısa: ğ önceki ünlüyü uzatır, k, g ve l ince ünlü yanında incelir
/// (c, ɟ, l), kalın ünlü yanında l kalınlaşır (ɫ), vurgu çoğunlukla kelimenin son hecesindedir.
class TinyVocaFrontend {
  static const symbols = [
    '<pad>', '<bos>', '<eos>', '<sp>', '<unk>', //
    ',', '.', '?', '!', ';', ':', '…', //
    'p', 'b', 't', 'd', 'k', 'ɡ', 'c', 'ɟ', 'f', 'v', 's', 'z', 'ʃ', 'ʒ', 'h', 'm', 'n', 'l', 'ɫ', 'r', 'j', 'tʃ', 'dʒ', //
    'a', 'e', 'i', 'o', 'u', 'y', 'ø', 'ɯ', 'aː', 'eː', 'iː', 'oː', 'uː', 'yː', 'øː', 'ɯː',
  ];
  static final Map<String, int> _id = {for (var i = 0; i < symbols.length; i++) symbols[i]: i};

  static const maxTokens = 500;

  static const _vowelOf = {
    'a': 'a', 'e': 'e', 'ı': 'ɯ', 'i': 'i', 'o': 'o', 'ö': 'ø', 'u': 'u', 'ü': 'y', //
    'â': 'aː', 'î': 'iː', 'û': 'uː',
  };
  static const _consonantOf = {
    'b': 'b', 'c': 'dʒ', 'ç': 'tʃ', 'd': 'd', 'f': 'f', 'g': 'ɡ', 'h': 'h', 'j': 'ʒ', 'k': 'k', 'l': 'l', //
    'm': 'm', 'n': 'n', 'p': 'p', 'r': 'r', 's': 's', 'ş': 'ʃ', 't': 't', 'v': 'v', 'y': 'j', 'z': 'z', //
    'q': 'k', 'w': 'v', 'x': 'ks',
  };
  static const _front = {'e', 'i', 'ø', 'y', 'eː', 'iː', 'øː', 'yː'};

  /// Vurgusu son hecede olmayan sık kelimeler: kelime → vurgulu ünlünün sırası (0'dan).
  static const _stressAt = {
    'merhaba': 0, 'evet': 0, 'hayır': 0, 'şimdi': 0, 'sonra': 0, 'nasıl': 0,
    'nerede': 0, 'nereye': 0, 'nereden': 0, 'lütfen': 0, 'belki': 0, 'ancak': 0, 'yalnız': 0,
    'şöyle': 0, 'böyle': 0, 'öyle': 0, 'sanki': 0, 'çünkü': 0, 'ama': 0, 'fakat': 0, 'hemen': 0,
    'dünya': 0, 'masa': 0, 'anne': 0, 'baba': 0, 'teyze': 0, 'amca': 0, 'abla': 0, 'ağabey': 0, 'ağbi': 0,
    'türkiye': 0, 'ankara': 0, 'izmir': 0, 'bursa': 0, 'antalya': 1, 'istanbul': 1, 'avrupa': 1, 'amerika': 1,
    'pazartesi': 1, 'cumartesi': 1, 'tamam': 1, 'mısır': 0, 'pencere': 0, 'lokanta': 1, 'iskele': 1,
    'kimse': 0, 'hepsi': 0, 'birkaç': 0, 'yine': 0, 'gene': 0, 'daha': 0, 'asla': 0,
  };

  /// Ekleri ne olursa olsun vurgusu ilk hecede kalan sözcük kökleri (eSpeak'in okuyuşu).
  static const _stemFirst = [
    'söyle', 'dinle', 'türkiye', 'kırmızı', 'sıra', 'bahçe', 'sessiz', 'gökyüzü', 'doğum', 'yüksek',
    'resim', 'bilim', 'nice', 'güle',
  ];

  /// Vurgusuz küçük kelimeler (soru eki, bağlaçlar).
  static const _unstressed = {'mi', 'mı', 'mu', 'mü', 'de', 'da', 'ki', 'ile', 've', 'ya', 'ne', 'ben', 'bir', 'bu', 'şu'};

  static String _lower(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  static final _letters = RegExp(r'[a-zçğıöşüâîûqwx]+');
  static final _pause = RegExp(r'[,.?!;:…]+');

  /// Bir kelimenin fonemleri ve vurguları.
  ///
  /// Kurallar, eSpeak NG'nin Türkçe sesinin gerçekte ürettiğiyle karşılaştırılarak seçildi:
  /// k hiç inceltilmez; g ince ünlüden önce ɟ olur (kalın ünlüden sonra gelirse g kalır: bugün);
  /// ğ, e ya da i ile ünlü arasında j okunur (yemeği, sevdiğim);
  /// l, kendinden sonraki (yoksa önceki) ünlü kalınsa ɫ olur; ğ önceki ünlüyü uzatır;
  /// k ve g'den sonraki â, û kısa okunur (g yine incelir: rüzgâr).
  static (List<String>, List<int>) word(String w) {
    final out = <String>[];
    final from = <int>[]; // her birimin geldiği harf
    final chars = w.split('');
    void add(String p, int i) {
      out.add(p);
      from.add(i);
    }

    for (var i = 0; i < chars.length; i++) {
      final ch = chars[i];
      if (ch == 'ğ') {
        final next = i + 1 < chars.length ? chars[i + 1] : '';
        if (out.isNotEmpty && (out.last == 'e' || out.last == 'i') && _vowelOf.containsKey(next)) {
          add('j', i);
          continue;
        }
        // ğ önceki ünlüyü uzatır.
        if (out.isNotEmpty && _isVowel(out.last) && !out.last.endsWith('ː')) {
          out[out.length - 1] = '${out.last}ː';
        }
        continue;
      }
      var v = _vowelOf[ch];
      if (v != null) {
        // "ı-ğ-ı", "u-ğ-u": aynı ünlü uzunsa tekrarını yut.
        if (out.isNotEmpty && out.last == '$vː' && i > 0 && chars[i - 1] == 'ğ') continue;
        if (v.endsWith('ː') && i > 0 && (chars[i - 1] == 'k' || chars[i - 1] == 'g')) v = v.substring(0, 1);
        add(v, i);
        continue;
      }
      final c = _consonantOf[ch];
      if (c == null) continue;
      if (c == 'ks') {
        add('k', i);
        add('s', i);
      } else {
        add(c, i);
      }
    }
    for (var i = 0; i < out.length; i++) {
      final p = out[i];
      if (p == 'ɡ') {
        final next = i + 1 < out.length && _isVowel(out[i + 1]) ? out[i + 1] : null;
        final prev = _prevVowel(out, i);
        final circumflex = from[i] + 1 < chars.length && 'âû'.contains(chars[from[i] + 1]);
        final front = next != null && _front.contains(next);
        final afterBack = prev != null && !_front.contains(prev);
        if (circumflex || (front && !afterBack)) out[i] = 'ɟ';
      } else if (p == 'l') {
        final ref = (i + 1 < out.length && _isVowel(out[i + 1])) ? out[i + 1] : (_prevVowel(out, i) ?? _nextVowel(out, i));
        if (ref != null && !_front.contains(ref)) out[i] = 'ɫ';
      }
    }
    final stress = List<int>.filled(out.length, 0);
    final vowels = [for (var i = 0; i < out.length; i++) if (_isVowel(out[i])) i];
    if (vowels.isNotEmpty && !_unstressed.contains(w)) {
      var at = vowels.length - 1;
      final fixed = _stressAt[w] ?? (_stemFirst.any(w.startsWith) ? 0 : null);
      final cut = _unstressedEnding(w, vowels.length);
      if (fixed != null && fixed < vowels.length) {
        at = fixed;
      } else if (cut != null) {
        final before = [for (final k in vowels) if (from[k] < cut) k];
        if (before.isNotEmpty) at = vowels.indexOf(before.last);
      }
      stress[vowels[at]] = 1;
    }
    return (out, stress);
  }

  static const _iV = '[ıiuü]';
  static const _anyV = '[aeıioöuüâîû]';

  /// Vurgu almayan ekler: vurgu bu ekten önceki heceye düşer. Ekin başladığı harfin yeri, yoksa null.
  static final _endings = <RegExp>[
    RegExp('yor(um|sun|uz|sunuz|lar|du|dum|dun|duk|dunuz|muş|sa)?\$'), // geliyor
    RegExp('[dt]$_iV' 'n$_iV' 'z\$'), // yaptınız
    RegExp('(?<=[^aeıioöuüâîû])m[ae]y$_iV\$'), // koy-mayı, yap-mayı
    RegExp('(?<=r)s[ae]\$'), // yağar-sa
    RegExp('(?<=$_anyV)r$_iV' 'z\$'), // görüşü-rüz
    // ders-imiz, öğretmen-imiz; "lar/ler"den sonra eSpeak "ları-mızı" diye ayırır
    RegExp('(?<![^aeıioöuüâîû]l[ae]r)(?<=[^aeıioöuüâîû])$_iV' 'm$_iV' 'z($_iV|[ae]|d[ae]|d[ae]n|$_iV' 'n|l[ae])?\$'),
    RegExp('(?<=$_anyV)m$_iV' 'z($_iV|[ae]|d[ae]|d[ae]n|$_iV' 'n|l[ae])?\$'), // kitapları-mızı, getirme-mizi
    RegExp('(?<=[^aeıioöuüâîû])$_iV' 'n$_iV' 'z($_iV|[ae]|d[ae]|d[ae]n|l[ae])?\$'), // ödevler-inizi
    RegExp('(?<=$_anyV)n$_iV' 'z($_iV|[ae]|d[ae]|d[ae]n|$_iV' 'n|l[ae])?\$'), // odası-nızı
    RegExp('y$_iV' '[mz]\$'), // olmalı-yız
    RegExp('[dt]$_iV' 'r\$'), // şehri-dir
    RegExp('(?<![ıiuü]n)(?<=[^aeıioöuüâîû])[cç][ae]\$'), // sen-ce, sessiz-ce, bah-çe (donunca değil)
    RegExp('(?<=[^aeıioöuüâîû])l[ae]\$'), // dikkat-le, sizin-le, öğ-le
  ];

  static int? _unstressedEnding(String w, int vowelCount) {
    if (vowelCount < 2) return null;
    for (final r in _endings) {
      final m = r.firstMatch(w);
      if (m != null && m.start > 0) return m.start;
    }
    // olumsuzluk: unut-ma, söyle-me (üç ya da daha çok heceli)
    if (vowelCount >= 3) {
      final m = RegExp('(?<=[^aeıioöuüâîû])m[ae]\$').firstMatch(w);
      if (m != null) return m.start;
    }
    return null;
  }

  static bool _isVowel(String p) => p.startsWith(RegExp('[aeiouyøɯ]'));
  static String? _nextVowel(List<String> ps, int i) {
    for (var k = i + 1; k < ps.length; k++) {
      if (_isVowel(ps[k])) return ps[k];
    }
    return null;
  }

  static String? _prevVowel(List<String> ps, int i) {
    for (var k = i - 1; k >= 0; k--) {
      if (_isVowel(ps[k])) return ps[k];
    }
    return null;
  }

  /// Bir cümleyi model girdisine çevirir: <bos> ... <eos>, kelimeler arasında <sp>,
  /// duraklama işaretleri kendi birimi olarak.
  static (List<String>, List<int>)? phonemize(String sentence) {
    final text = _lower(TurkishText.normalize(sentence)).replaceAll(RegExp("['’`]"), '');
    final symbols = <String>['<bos>'];
    final stress = <int>[0];
    var any = false;
    var pos = 0;
    final marks = _pause.allMatches(text).toList();
    var mi = 0;
    while (pos <= text.length) {
      final end = mi < marks.length ? marks[mi].start : text.length;
      final phrase = text.substring(pos, end);
      final punct = mi < marks.length ? marks[mi][0]!.substring(0, 1) : '';
      final words = _letters.allMatches(phrase).map((m) => m[0]!).toList();
      var wrote = false;
      for (final w in words) {
        final (p, s) = word(w);
        if (p.isEmpty) continue;
        if (symbols.last != '<bos>' && !_pause.hasMatch(symbols.last)) {
          symbols.add('<sp>');
          stress.add(0);
        }
        symbols.addAll(p);
        stress.addAll(s);
        wrote = true;
        any = true;
      }
      if (punct.isNotEmpty && (wrote || symbols.last != '<bos>' && !_pause.hasMatch(symbols.last))) {
        symbols.add(punct);
        stress.add(0);
      }
      if (mi >= marks.length) break;
      pos = marks[mi].end;
      mi++;
    }
    if (!any) return null;
    symbols.add('<eos>');
    stress.add(0);
    return (symbols, stress);
  }

  static List<int> ids(List<String> symbols) => [for (final s in symbols) _id[s] ?? _id['<unk>']!];

  static final _sentenceEnd = RegExp(r'''(?<=[.!?…]["')\]»]?)\s+(?=\S)''');

  /// Metni cümlelere böler; sonu işaretsizse nokta ekler, çok uzun cümleyi virgüllerden ya da
  /// ortadan böler.
  static List<(List<int>, List<int>)> utterances(String text) {
    var t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) return const [];
    if (!RegExp(r'''[.!?…,;:]["')\]»]*$''').hasMatch(t)) t = '$t.';
    final out = <(List<int>, List<int>)>[];
    void read(String piece) {
      final r = phonemize(piece);
      if (r == null) return;
      if (r.$1.length <= maxTokens) {
        out.add((ids(r.$1), r.$2));
        return;
      }
      var parts = piece.split(RegExp(r'(?<=[,;:])\s+'));
      if (parts.length < 2) {
        final words = piece.split(' ');
        if (words.length < 2) return;
        final half = (words.length + 1) ~/ 2;
        parts = [words.sublist(0, half).join(' '), words.sublist(half).join(' ')];
      }
      for (final p in parts) {
        read(p);
      }
    }

    for (final s in t.split(_sentenceEnd)) {
      read(s);
    }
    return out;
  }
}

/// Tiny-Voca: tek ONNX dosyalı, iki sesli (erkek, kadın) küçük Türkçe ses modeli. 24 kHz.
class TinyVocaTts {
  TinyVocaTts._(this._s, this.voice);

  static const sampleRate = 24000;
  static const peak = 0.99;
  final OrtSession _s;

  /// 0: erkek, 1: kadın.
  final int voice;

  static TinyVocaTts open(String dir, {int voice = 0, int threads = 2}) {
    final path = '$dir${Platform.pathSeparator}model.onnx';
    if (!File(path).existsSync()) throw OrtException('Eksik ses dosyası: model.onnx');
    return TinyVocaTts._(Ort.instance.open(path, threads: threads), voice);
  }

  Float32List generate(String text, {double speed = 1.0}) {
    final parts = <Float32List>[];
    for (final (ids, stress) in TinyVocaFrontend.utterances(text)) {
      final out = _s.run({
        'tokens': OrtTensor.int64(ids, [1, ids.length]),
        'stress': OrtTensor.int64(stress, [1, stress.length]),
        'voice': OrtTensor.int64([voice], [1]),
        'speed': OrtTensor.float([speed <= 0 ? 1.0 : speed], [1]),
        'pitch_shift': OrtTensor.float([0], [1]),
        'pitch_range': OrtTensor.float([1], [1]),
      });
      parts.add(out['audio']!.floats);
    }
    final total = parts.fold<int>(0, (a, b) => a + b.length);
    final audio = Float32List(total);
    var o = 0, loudest = 0.0;
    for (final p in parts) {
      audio.setAll(o, p);
      o += p.length;
    }
    for (final v in audio) {
      loudest = math.max(loudest, v.abs());
    }
    if (loudest > peak) {
      final k = peak / loudest;
      for (var i = 0; i < audio.length; i++) {
        audio[i] *= k;
      }
    }
    return audio;
  }

  void free() => _s.close();
}
