import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'ort/ort.dart';
import 'tr_text.dart';

/// Harf okuyan Türkçe ses ailesi: EMA Lightning ve ondan türeyen Okur ile Ahenk Cep.
///
/// Üçü de aynı yolu izler: metin harflere çevrilir, bir model her harfin süresini tahmin eder,
/// harfler kelimelere ve 25 kare/saniyelik bir zaman çizelgesine yerleştirilir, gürültüden
/// ses gizil değişkenleri üretilir, son model bunları 48 kHz sese çevirir. Aralarındaki fark
/// yalnızca grafiklerin nasıl bölündüğü ve birkaç ayrıntı:
///
/// * EMA Lightning: text → sound (4 adımlık, gürültü [1,4,T,64]) → decoder
/// * Okur: text → sample (4 adım, gürültü [4,1,T,64], çıktı [1,64,T]) → decoder
/// * Ahenk Cep: text (+ duygu) → cond → step × 16 → decoder (100 karelik pencereler)
enum EmaKind { ema, okur, ahenk }

class EmaVoiceFiles {
  /// Model klasöründe her türün beklediği dosyalar.
  static List<String> of(EmaKind kind) => switch (kind) {
        EmaKind.ema => const ['text.onnx', 'sound.onnx', 'decoder.onnx'],
        EmaKind.okur => const ['text.onnx', 'sample.onnx', 'decoder.onnx'],
        EmaKind.ahenk => const ['text.onnx', 'cond.onnx', 'step.onnx', 'decoder.onnx'],
      };

  static EmaKind? kindOf(String engine) => switch (engine) {
        'ema' => EmaKind.ema,
        'okur' => EmaKind.okur,
        'ahenk' => EmaKind.ahenk,
        _ => null,
      };
}

/// Metni modelin harflerine çevirir ve parçalara böler.
class EmaFrontend {
  EmaFrontend(this.symbols) : _stoi = {for (var i = 0; i < symbols.length; i++) symbols[i]: i};

  final List<String> symbols;
  final Map<String, int> _stoi;

  /// EMA Lightning ve Ahenk Cep'in harfleri.
  static const emaSymbols = [
    '<pad>', '<unk>', ' ', '!', '"', '%', '&', "'", '(', ')', ',', '-', '.', '/', ':', ';', '?', //
    'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's', 't', //
    'u', 'v', 'w', 'x', 'y', 'z', 'ç', 'ö', 'ü', 'ğ', 'ı', 'ş',
  ];

  /// Okur'un harfleri (sıra farklı; şapkalı â, î, û da var).
  static const okurSymbols = [
    '<pad>', '<unk>', ' ', '!', '"', '%', '&', "'", '(', ')', ',', '-', '.', '/', ':', ';', '?', //
    'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's', 't', //
    'u', 'v', 'w', 'x', 'y', 'z', 'ç', 'ğ', 'ı', 'ö', 'ş', 'ü', 'â', 'î', 'û',
  ];

  static const _typography = {
    '’': "'", '‘': "'", 'ʼ': "'", '´': "'", '`': "'", '“': '"', '”': '"', '„': '"', '«': '"', '»': '"',
    '–': '-', '—': '-', '−': '-', '…': '...',
  };

  // Aksanı atılınca okunabilecek harfler (é → e gibi).
  static const _plain = {
    'à': 'a', 'á': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
    'ì': 'i', 'í': 'i', 'ï': 'i', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ù': 'u', 'ú': 'u', //
    'ñ': 'n', 'ý': 'y', 'ÿ': 'y', 'ō': 'o', 'ū': 'u', 'ā': 'a', 'ē': 'e', 'ī': 'i', 'ś': 's', 'ź': 'z', //
    'ż': 'z', 'ć': 'c', 'ń': 'n', 'ł': 'l', 'ß': 'ss', 'æ': 'ae', 'œ': 'oe', 'ø': 'o', //
    'â': 'a', 'î': 'i', 'û': 'u',
  };

  static final _unsafe = RegExp(r'[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]', unicode: true);

  static String turkishLower(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  /// Yazıyı modelin okuyabileceği küçük harflere indirger; bilinmeyen her şey boşluk olur.
  String alphabet(String text) {
    final buf = StringBuffer();
    for (final rune in turkishLower(text).runes) {
      final raw = String.fromCharCode(rune);
      final ch = _typography[raw] ?? raw;
      bool readable(String s) => s.isNotEmpty && s.split('').every(_stoi.containsKey);
      if (readable(ch)) {
        buf.write(ch);
      } else {
        final plain = _plain[ch];
        buf.write(plain != null && readable(plain) ? plain : ' ');
      }
    }
    return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Tam ön işlem: sayılar yazıya, sonra harflere.
  String prepare(String text) {
    text = text.replaceAll(_unsafe, ' ');
    if (text.trim().isEmpty) return '';
    return alphabet(TurkishText.normalize(text));
  }

  static final _cuts = <(RegExp, double)>[
    (RegExp(r'''[.!?]+["')]*(?= )'''), 0.25),
    (RegExp(r'[,;:](?= )'), 0.12),
    (RegExp(r'\S(?= )'), 0.12),
  ];

  static String _finish(String p) {
    if (RegExp(r'[.!?]$').hasMatch(p.replaceAll(RegExp(r'''["')]+$'''), ''))) return p;
    return '${p.replaceAll(RegExp(r'[,;:\- ]+$'), '')}.';
  }

  /// Metni modelin rahat okuyacağı uzunlukta parçalara böler; her parçanın ardındaki sessizlik
  /// (saniye) ile birlikte döner.
  static List<(String, double)> chunk(String text, double speed) {
    final limit = (math.min(250.0, 180 * speed)).floor().clamp(40, 250);
    final pieces = <(String, double)>[];
    var rest = text.trim();
    final letter = RegExp(r'[a-zçğıöşüâîû]');
    while (rest.isNotEmpty) {
      var cut = rest.length;
      var pause = 0.0;
      if (rest.length > limit) {
        cut = limit;
        final win = rest.substring(0, math.min(rest.length, limit + 1));
        for (final (re, gap) in _cuts) {
          final ends = re.allMatches(win).map((m) => m.end).toList();
          if (ends.isNotEmpty) {
            cut = ends.last;
            pause = gap;
            break;
          }
        }
      }
      final piece = rest.substring(0, cut).trim();
      rest = rest.substring(cut).trim();
      if (letter.hasMatch(piece)) pieces.add((_finish(piece), pause));
    }
    if (pieces.isNotEmpty) pieces[pieces.length - 1] = (pieces.last.$1, 0.0);
    return pieces;
  }

  /// Bir parçanın harf numaraları ve kelime çizelgesi.
  EmaPiece encode(String piece) {
    final chars = piece.runes.map(String.fromCharCode).toList();
    final ids = [for (final c in chars) _stoi[c] ?? 1];
    final starts = <int>[];
    for (var i = 0; i < chars.length; i++) {
      if (chars[i] != ' ' && (i == 0 || chars[i - 1] == ' ')) starts.add(i);
    }
    if (starts.isEmpty) starts.add(0);
    final bounds = [0, ...starts.skip(1), chars.length];
    final cw = <int>[], wstart = <int>[];
    for (var w = 0; w + 1 < bounds.length; w++) {
      for (var i = bounds[w]; i < bounds[w + 1]; i++) {
        cw.add(w);
        wstart.add(bounds[w]);
      }
    }
    return EmaPiece(ids, cw, wstart);
  }
}

class EmaPiece {
  final List<int> ids;
  final List<int> cw;
  final List<int> wstart;
  EmaPiece(this.ids, this.cw, this.wstart);
  int get length => ids.length;
  int get words => cw.isEmpty ? 0 : cw.last + 1;
}

/// Harf sürelerinden kare çizelgesi: her karenin hangi kelimede ve kelimenin neresinde olduğu.
class EmaTimeline {
  final Float32List dur;
  final List<int> fw;
  final List<double> fp;
  EmaTimeline(this.dur, this.fw, this.fp);
  int get frames => fw.length;

  static int roundHalfEven(double x) {
    final f = x.floorToDouble();
    final d = x - f;
    if (d > 0.5) return f.toInt() + 1;
    if (d < 0.5) return f.toInt();
    return f.toInt().isEven ? f.toInt() : f.toInt() + 1;
  }

  /// EMA Lightning ve Ahenk Cep: her kelime kendi süresinin yuvarlağı kadar kare alır (1 ile 250 arası).
  /// Okur ([cumulative]): yuvarlama toplam üzerinden yapılır, kelime 0 kare de alabilir.
  static EmaTimeline plan(List<double> rawDur, List<int> cw, double speed,
      {bool cumulative = false, int maxWord = 250, int maxFrames = 3000}) {
    final l = cw.length;
    final s = speed <= 0 ? 1.0 : speed;
    final dur = Float32List(l);
    for (var i = 0; i < l; i++) {
      dur[i] = rawDur[i] / s;
    }
    final nWords = l == 0 ? 0 : cw.last + 1;
    final sums = List<double>.filled(nWords, 0);
    for (var i = 0; i < l; i++) {
      sums[cw[i]] += dur[i];
    }
    final counts = List<int>.filled(nWords, 0);
    if (cumulative) {
      var total = 0.0;
      var prev = 0;
      for (var w = 0; w < nWords; w++) {
        total += sums[w];
        final end = roundHalfEven(total);
        counts[w] = math.max(0, end - prev);
        prev = end;
      }
    } else {
      for (var w = 0; w < nWords; w++) {
        counts[w] = roundHalfEven(sums[w]).clamp(1, maxWord);
      }
    }
    final fw = <int>[];
    final fp = <double>[];
    for (var w = 0; w < nWords && fw.length < maxFrames; w++) {
      for (var k = 0; k < counts[w] && fw.length < maxFrames; k++) {
        fw.add(w);
        fp.add(k / counts[w]);
      }
    }
    return EmaTimeline(dur, fw, fp);
  }
}

/// Tekrarlanabilir normal dağılımlı gürültü (mulberry32 + Box-Muller, EMA'nın tarayıcı sürümündeki gibi).
class EmaNoise {
  EmaNoise(int seed) : _a = seed & 0xffffffff;
  int _a;
  double? _spare;

  double _uniform() {
    _a = (_a + 0x6d2b79f5) & 0xffffffff;
    var t = _a;
    t = _imul(t ^ (t >>> 15), t | 1);
    t ^= (t + _imul(t ^ (t >>> 7), t | 61)) & 0xffffffff;
    return (((t ^ (t >>> 14)) & 0xffffffff) + 1) / 4294967297;
  }

  static int _imul(int a, int b) => (a * b) & 0xffffffff;

  double next() {
    final s = _spare;
    if (s != null) {
      _spare = null;
      return s;
    }
    final u1 = _uniform(), u2 = _uniform();
    final r = math.sqrt(-2 * math.log(u1));
    _spare = r * math.sin(2 * math.pi * u2);
    return r * math.cos(2 * math.pi * u2);
  }

  Float32List fill(int n) {
    final out = Float32List(n);
    for (var i = 0; i < n; i++) {
      out[i] = next();
    }
    return out;
  }
}

/// Bir EMA ailesi sesi: model klasöründeki grafikleri açar ve metni sese çevirir.
class EmaTts {
  EmaTts._(this.kind, this.frontend, this._s, {this.style = 0});

  static const sampleRate = 48000;
  static const hop = 1920;
  static const latentDim = 64;

  final EmaKind kind;
  final EmaFrontend frontend;
  final Map<String, OrtSession> _s;

  /// Ahenk Cep'in duygu numarası (0: nötr, 3: neşeli ...).
  final int style;

  /// Ahenk Cep'in örnekleme adımı ve yönlendirme gücü (modelin önerdiği değerler).
  static const steps = 16;
  static const cfg = 2.0;

  static EmaTts open(String dir, EmaKind kind, {int style = 0, int threads = 2}) {
    final ort = Ort.instance;
    final sessions = <String, OrtSession>{};
    try {
      for (final f in EmaVoiceFiles.of(kind)) {
        final path = '$dir${Platform.pathSeparator}$f';
        if (!File(path).existsSync()) throw OrtException('Eksik ses dosyası: $f');
        sessions[f.replaceAll('.onnx', '')] = ort.open(path, threads: threads);
      }
    } catch (_) {
      for (final s in sessions.values) {
        s.close();
      }
      rethrow;
    }
    final symbols = kind == EmaKind.okur ? EmaFrontend.okurSymbols : EmaFrontend.emaSymbols;
    return EmaTts._(kind, EmaFrontend(symbols), sessions, style: style);
  }

  /// Metni seslendirir; 48 kHz örnekler döner.
  Float32List generate(String text, {double speed = 1.0, int seed = 0}) {
    final spoken = frontend.prepare(text);
    final pieces = EmaFrontend.chunk(spoken, speed);
    final parts = <Float32List>[];
    for (var i = 0; i < pieces.length; i++) {
      final (p, pause) = pieces[i];
      parts.add(_piece(frontend.encode(p), speed, (seed * 1000003 + i) & 0xffffffff));
      if (pause > 0) parts.add(Float32List((pause * sampleRate).round()));
    }
    final total = parts.fold<int>(0, (a, b) => a + b.length);
    final out = Float32List(total);
    var o = 0;
    for (final p in parts) {
      out.setAll(o, p);
      o += p.length;
    }
    return out;
  }

  Float32List _piece(EmaPiece p, double speed, int seed) {
    final l = p.length;
    final ids = OrtTensor.int64(p.ids, [1, l]);
    final cw = OrtTensor.int64(p.cw, [1, l]);
    final wstart = OrtTensor.int64(p.wstart, [1, l]);
    final t1 = _s['text']!.run({
      'ids': ids,
      if (kind == EmaKind.ahenk) 'style': OrtTensor.int64([style], [1]),
    });
    final h = t1['h']!;
    final plan = EmaTimeline.plan(t1['dur']!.floats, p.cw, speed, cumulative: kind == EmaKind.okur);
    final t = plan.frames;
    if (t == 0) return Float32List(0);
    final timeline = {
      'h': h,
      'dur': OrtTensor(plan.dur, [1, l]),
      'cw': cw,
      'wstart': wstart,
      'fw': OrtTensor.int64(plan.fw, [1, t]),
      'fp': OrtTensor.float(plan.fp, [1, t]),
    };
    final noise = EmaNoise(seed);
    switch (kind) {
      case EmaKind.ema:
        final lat = _s['sound']!.run({...timeline, 'noise': OrtTensor(noise.fill(4 * t * latentDim), [1, 4, t, latentDim])});
        return _s['decoder']!.run({'latents': lat['latents']!})['audio']!.floats;
      case EmaKind.okur:
        final z = _s['sample']!.run({...timeline, 'noise': OrtTensor(noise.fill(4 * t * latentDim), [4, 1, t, latentDim])});
        return _s['decoder']!.run({'z': z['z']!})['audio']!.floats;
      case EmaKind.ahenk:
        final cond = _s['cond']!.run(timeline)['cond']!;
        var x = OrtTensor(noise.fill(t * latentDim), [1, t, latentDim]);
        final dt = OrtTensor.float([1 / steps], [1]);
        final g = OrtTensor.float([cfg], [1]);
        for (var k = 0; k < steps; k++) {
          x = _s['step']!.run({'x': x, 'cond': cond, 't': OrtTensor.float([k / steps], [1]), 'dt': dt, 'cfg': g})['x_next']!;
        }
        return _decodeWindows(x.floats, t);
    }
  }

  /// Ahenk Cep'in çözücüsü 100 karelik pencerelerle, iki yanda 8 kare bağlamla çalışır.
  Float32List _decodeWindows(Float32List lat, int frames, {int window = 100, int context = 8}) {
    final out = <Float32List>[];
    for (var s = 0; s < frames; s += window) {
      final e = math.min(frames, s + window);
      final a = math.max(0, s - context);
      final b = math.min(frames, e + context);
      final len = b - a;
      final z = Float32List(latentDim * len);
      for (var i = 0; i < len; i++) {
        for (var c = 0; c < latentDim; c++) {
          z[c * len + i] = lat[(a + i) * latentDim + c];
        }
      }
      final audio = _s['decoder']!.run({'z': OrtTensor(z, [1, latentDim, len])})['audio']!.floats;
      final from = (s - a) * hop, to = math.min(audio.length, (e - a) * hop);
      out.add(Float32List.sublistView(audio, math.min(from, to), to));
    }
    final total = out.fold<int>(0, (a, b) => a + b.length);
    final res = Float32List(total);
    var o = 0;
    for (final p in out) {
      res.setAll(o, p);
      o += p.length;
    }
    return res;
  }

  void free() {
    for (final s in _s.values) {
      s.close();
    }
    _s.clear();
  }
}
