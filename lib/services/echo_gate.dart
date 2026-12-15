import 'dart:math' as math;
import 'dart:typed_data';

/// Robot konuşurken mikrofona gelen sesin robotun kendi sesi mi, yoksa araya giren bir
/// çocuğun sesi mi olduğunu kabaca ayırır.
///
/// Robotun ne zaman ne kadar yüksek konuştuğu bilinir (ağız hareketi için çıkarılan ses
/// zarfı). Hoparlörden mikrofona dönen ses bu zarfla orantılıdır; oran konuşma sırasında
/// öğrenilir. Mikrofondaki ses, robotun sesinden beklenenin belirgin biçimde üstüne çıkarsa
/// (özellikle robotun kelime aralarında) biri konuşuyor sayılır.
class EchoGate {
  /// Beklenen yankının kaç katı ses "araya giren konuşma" sayılsın (~ +8 dB).
  static const double overFactor = 2.5;

  /// Konuşma sayılması için gereken kesintisiz süre (ms).
  static const int minSpeechMs = 180;

  final List<double> _ratios = [];
  int _runMs = 0;
  int? _runStart;

  /// Araya giren konuşmanın başladığı örnek (kayıt başından itibaren); yoksa null.
  int? speechStart;

  void reset() {
    _ratios.clear();
    _runMs = 0;
    _runStart = null;
    speechStart = null;
  }

  double? get echoRatio {
    if (_ratios.length < 3) return null;
    final s = [..._ratios]..sort();
    return s[s.length ~/ 2];
  }

  /// Bir ses parçasını değerlendirir. [env] robotun o anki ses zarfı (0..1, gecikme payıyla
  /// çevresindeki en yüksek değer), [noiseRms] ortam gürültüsü. Parça konuşma sayıldıysa true.
  bool add(int startSample, int length, double rms, double env, double noiseRms) {
    final ms = length * 1000 ~/ 16000;
    if (env > 0.25 && rms > 0) {
      _ratios.add(rms / env);
      if (_ratios.length > 40) _ratios.removeAt(0);
    }
    final k = echoRatio;
    final expected = env <= 0.02 ? 0.0 : (k == null ? double.infinity : k * env);
    final threshold = math.max(math.max(noiseRms * 3.2, 0.004), expected * overFactor);
    final speech = rms > threshold;
    if (speech) {
      _runStart ??= startSample;
      _runMs += ms;
      if (_runMs >= minSpeechMs && speechStart == null) speechStart = _runStart;
    } else {
      _runMs = 0;
      _runStart = null;
    }
    return speech;
  }

  static double rmsOf(Float32List x) {
    if (x.isEmpty) return 0;
    double s = 0;
    for (final v in x) {
      s += v * v;
    }
    return math.sqrt(s / x.length);
  }
}
