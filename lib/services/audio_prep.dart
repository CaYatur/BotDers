import 'dart:math' as math;
import 'dart:typed_data';

/// Ses tanımaya gitmeden önce kaydı hazırlar.
///
/// Whisper uzun sessizlik görünce "(Müzik)", "Altyazı M.K." gibi uydurma metinler yazabilir,
/// çok kısık sesi de iyi anlamaz. Bu yüzden:
/// * baştaki ve sondaki sessizliği kırpar (konuşmanın kenarından biraz pay bırakarak),
/// * kısık kaydı makul bir seviyeye yükseltir,
/// * Whisper'ın cümlenin sonunu yutmaması için sona kısa bir sessizlik ekler.
class AudioPrep {
  /// Konuşmanın önünde bırakılan pay (saniye).
  static const double leadPad = 0.30;

  /// Konuşmanın arkasında bırakılan pay (saniye).
  static const double tailPad = 0.45;

  /// Sona eklenen sessizlik (saniye).
  static const double trailingSilence = 0.35;

  static const double _frameSec = 0.03;

  /// Kayıttaki konuşma bölümünü bulur ve hazırlanmış örnekleri döndürür.
  /// Konuşma bulunamazsa kaydın kendisini (yalnızca seviyesi ayarlanmış) döndürür.
  static Float32List prepare(Float32List x, int sampleRate) {
    if (x.isEmpty) return x;
    final frame = math.max(1, (sampleRate * _frameSec).round());
    final n = (x.length / frame).ceil();
    final rms = List<double>.filled(n, 0);
    for (var i = 0; i < n; i++) {
      final s = i * frame;
      final e = math.min(x.length, s + frame);
      double sum = 0;
      for (var j = s; j < e; j++) {
        sum += x[j] * x[j];
      }
      rms[i] = math.sqrt(sum / math.max(1, e - s));
    }
    final sorted = [...rms]..sort();
    final floor = sorted[(sorted.length * 0.2).floor().clamp(0, sorted.length - 1)];
    final peakRms = sorted.last;
    // Konuşma eşiği: gürültü tabanının ~3 katı (≈ +10 dB) ve en yüksek bölümün %12'si.
    final thr = math.max(math.max(floor * 3.2, peakRms * 0.12), 0.0015);

    var first = -1, last = -1;
    for (var i = 0; i < n; i++) {
      if (rms[i] > thr) {
        if (first < 0) first = i;
        last = i;
      }
    }

    Float32List y;
    if (first < 0 || peakRms < 0.002) {
      y = Float32List.fromList(x);
    } else {
      final start = math.max(0, first * frame - (leadPad * sampleRate).round());
      final end = math.min(x.length, (last + 1) * frame + (tailPad * sampleRate).round());
      y = Float32List.sublistView(x, start, end);
      y = Float32List.fromList(y);
    }

    // Seviye: en yüksek tepe ~0.9 olacak şekilde, en fazla 12 kat yükselt; hiç kısma.
    double peak = 0;
    for (final v in y) {
      final a = v.abs();
      if (a > peak) peak = a;
    }
    if (peak > 0 && peak < 0.9) {
      final g = math.min(12.0, 0.9 / peak);
      if (g > 1.05) {
        for (var i = 0; i < y.length; i++) {
          y[i] = (y[i] * g).clamp(-1.0, 1.0);
        }
      }
    }

    final pad = (trailingSilence * sampleRate).round();
    final out = Float32List(y.length + pad);
    out.setRange(0, y.length, y);
    return out;
  }

  /// Kısa sözlerin ("on", "evet", "İzcan") başına ve sonuna sessizlik ekler. Whisper çok kısa
  /// kayıtta sözü çoğu zaman yanlış yazıyor ya da hiç yazmıyor; ölçümlerde önüne ~0,5 sn,
  /// arkasına ~1 sn sessizlik koymak kısa sayıları ve adı daha sık doğru çıkardı.
  static Float32List padShort(Float32List x, int sampleRate,
      {double shortSec = 1.6, double lead = 0.3, double tail = 0.7}) {
    if (x.isEmpty || x.length >= shortSec * sampleRate) return x;
    final l = (lead * sampleRate).round();
    final t = (tail * sampleRate).round();
    final out = Float32List(x.length + l + t);
    out.setRange(l, l + x.length, x);
    return out;
  }

  /// Bir sesin perdesini [factor] kat yükseltir/alçaltır (süre de 1/factor olur).
  /// Konuşma hızı sentezde factor ile çarpılarak telafi edilir; sonuçta süre aynı kalır.
  static Float32List shiftPitch(Float32List x, double factor) {
    if ((factor - 1).abs() < 0.005 || x.isEmpty) return x;
    final n = (x.length / factor).floor();
    final y = Float32List(n);
    for (var i = 0; i < n; i++) {
      final p = i * factor;
      final a = p.floor();
      final f = p - a;
      final b = math.min(a + 1, x.length - 1);
      y[i] = x[math.min(a, x.length - 1)] * (1 - f) + x[b] * f;
    }
    return y;
  }

  /// Örnekleme hızını değiştirir (doğrusal ara değer; hız testi için yeterli).
  static Float32List resample(Float32List x, int from, int to) {
    if (from == to || x.isEmpty) return x;
    return shiftPitch(x, from / to);
  }
}
