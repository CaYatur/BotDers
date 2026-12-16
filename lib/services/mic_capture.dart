import 'dart:typed_data';

/// Mikrofonun açılış ayarı. Bazı tabletlerde (ör. ucuz Android 10 cihazlar) 16 kHz ya da
/// "ses tanıma" kaynağı açılmıyor veya sessiz (hep sıfır) ses veriyor; o zaman sıradaki
/// ayar denenir. Ses 16 kHz değilse uygulama içinde 16 kHz'e çevrilir.
class MicConfig {
  final String source;
  final int rate;
  final bool autoGain;
  const MicConfig(this.source, this.rate, this.autoGain);

  String get label {
    final src = switch (source) {
      'mic' => 'normal mikrofon',
      'voiceCommunication' => 'görüşme mikrofonu',
      'camcorder' => 'kamera mikrofonu',
      'unprocessed' => 'işlenmemiş ses',
      _ => 'ses tanıma mikrofonu',
    };
    final khz = rate % 1000 == 0 ? '${rate ~/ 1000}' : (rate / 1000).toStringAsFixed(1);
    return '$src, $khz kHz${autoGain ? ', otomatik kazanç' : ''}';
  }

  @override
  bool operator ==(Object other) =>
      other is MicConfig && other.source == source && other.rate == rate && other.autoGain == autoGain;

  @override
  int get hashCode => Object.hash(source, rate, autoGain);

  @override
  String toString() => '$source@$rate${autoGain ? '+agc' : ''}';

  /// Denenecek ayarlar: önce kullanıcının seçtiği, sonra en sade olanlar ve donanımın
  /// her zaman desteklediği 48 / 44,1 kHz.
  static List<MicConfig> fallbacks(String userSource, bool userAutoGain) {
    final list = <MicConfig>[
      MicConfig(userSource, 16000, userAutoGain),
      const MicConfig('mic', 16000, false),
      const MicConfig('mic', 48000, false),
      const MicConfig('mic', 44100, false),
      const MicConfig('voiceRecognition', 48000, false),
      const MicConfig('camcorder', 48000, false),
    ];
    final seen = <MicConfig>{};
    return [for (final c in list) if (seen.add(c)) c];
  }
}

/// Mikrofondan gelen sesin durumu.
enum MicVerdict { wait, ok, noData, silent }

/// Dinleme başladıktan [elapsedMs] sonra mikrofonun çalışıp çalışmadığına karar verir.
/// Hiç ses parçası gelmediyse [MicVerdict.noData]; gelen her örnek tam sıfırsa (sistem
/// mikrofonu başka bir uygulamaya vermiş ya da kaynak çalışmıyor) [MicVerdict.silent].
/// Sessiz bir odada bile mikrofon hiçbir zaman tam sıfır vermez.
MicVerdict micVerdict({required int elapsedMs, required int samples, required int nonZero, int checkMs = 3000}) {
  if (nonZero > 0) return MicVerdict.ok;
  if (elapsedMs < checkMs) return MicVerdict.wait;
  if (samples == 0) return MicVerdict.noData;
  return MicVerdict.silent;
}

/// Gelen sesi 16 kHz'e çevirir (parça parça; parçalar arasında kaldığı yeri hatırlar).
/// Örnekleri ortalayarak (basit alçak geçiren süzgeç) aradeğerleme yapar.
class Resampler16k {
  final int fromRate;
  final double _step;
  double _pos = 0; // bir sonraki çıkış örneğinin giriş içindeki yeri (önceki son örnek = -1)
  double _last = 0;

  Resampler16k(this.fromRate) : _step = fromRate / 16000.0;

  bool get passthrough => fromRate == 16000;

  Float32List process(Float32List input) {
    if (passthrough || input.isEmpty) return input;
    final n = input.length;
    final out = <double>[];
    double at(int i) => i < 0 ? _last : input[i];
    // Adım 2 ve üstündeyse yakın örneklerin ortalaması alınır (yüksek sesler katlanıp
    // konuşmayı bozmasın diye basit bir süzgeç).
    final half = _step >= 2 ? (_step / 2).floor() : 0;
    while (_pos <= n - 1) {
      final i = _pos.floor();
      final frac = _pos - i;
      double v;
      if (half > 0) {
        double sum = 0;
        var cnt = 0;
        for (var k = i - half; k <= i + half; k++) {
          if (k < -1 || k > n - 1) continue;
          sum += at(k);
          cnt++;
        }
        v = sum / cnt;
      } else {
        if (frac > 0 && i + 1 > n - 1) break; // sonraki örnek bir sonraki parçada
        final a = at(i);
        v = frac == 0 ? a : a + (input[i + 1] - a) * frac;
      }
      out.add(v);
      _pos += _step;
    }
    _pos -= n;
    _last = input[n - 1];
    return Float32List.fromList(out);
  }
}

/// Mikrofonun tanı bilgisi (yönetim ekranında gösterilir).
class MicDiag {
  String engine = '';
  String config = '';
  int rate = 16000;
  int chunks = 0;
  int samples = 0;
  int nonZero = 0;
  double lastDb = -160;
  String state = 'Henüz dinlenmedi';
  String lastError = '';
  bool permissionDenied = false;

  /// Hiçbir ayarla mikrofondan ses alınamadı.
  bool captureFailed = false;
  DateTime? updatedAt;

  void resetCounters() {
    chunks = 0;
    samples = 0;
    nonZero = 0;
  }
}
