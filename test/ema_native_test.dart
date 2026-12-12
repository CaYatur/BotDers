// Yerel onnxruntime ile gerçek denemeler. Yalnızca ortam değişkenleri verilince çalışır:
//
//   ORT_TEST_MODEL=/yol/tiny.onnx     küçük bir deneme modeli (a*2, b+1)
//   EMA_MODELS_DIR=/yol/modeller      içinde ema-lightning, okur-tts, ahenk-cep klasörleri
//   EMA_OUT=/yol/cikti                üretilen sesler (wav) ve karşılaştırma dosyaları
//
// Linux'ta LD_LIBRARY_PATH, sherpa_onnx_linux'un libonnxruntime.so klasörünü göstermelidir.
import 'dart:io';

import 'package:bot_ders/services/ema_tts.dart';
import 'package:bot_ders/services/ort/ort.dart';
import 'package:bot_ders/services/wav_encoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final env = Platform.environment;

  test('onnxruntime C arayüzü küçük modeli çalıştırır', () {
    final ort = Ort.instance;
    expect(ort.version, startsWith('1.'));
    final s = ort.open(env['ORT_TEST_MODEL']!);
    expect(s.inputs, ['a', 'b']);
    expect(s.outputs, ['y', 'z']);
    final out = s.run({
      'a': OrtTensor.float([1, 2.5, -3], [1, 3]),
      'b': OrtTensor.int64([7, 0, -1], [1, 3]),
    });
    expect(out['y']!.floats, [2, 5, -6]);
    expect(out['y']!.shape, [1, 3]);
    expect(out['z']!.ints, [8, 1, 0]);
    expect(() => s.run({'a': OrtTensor.float([1], [1, 1])}), throwsArgumentError);
    // Yanlış boyut sayısı: onnxruntime'ın hatası okunur bir istisnaya dönmeli.
    expect(
        () => s.run({
              'a': OrtTensor.float([1, 2], [2]),
              'b': OrtTensor.int64([1, 2, 3], [1, 3]),
            }),
        throwsA(isA<OrtException>()));
    s.close();
  }, skip: env['ORT_TEST_MODEL'] == null ? 'ORT_TEST_MODEL verilmedi' : false);

  const sentences = [
    'Merhaba, ben İZCAN. Bugün ilk dersimiz matematik.',
    'Teneffüs 09.55 te bitiyor, sınıfa dönmeyi unutmayın!',
    'Sence gökyüzü neden mavi görünüyor?',
  ];

  for (final (dir, kind) in [
    ('ema-lightning', EmaKind.ema),
    ('okur-tts', EmaKind.okur),
    ('ahenk-cep', EmaKind.ahenk),
  ]) {
    test('$dir gerçek modelle konuşur', () {
      final root = env['EMA_MODELS_DIR']!;
      final out = Directory(env['EMA_OUT'] ?? '${Directory.systemTemp.path}/ema_out')..createSync(recursive: true);
      final watch = Stopwatch()..start();
      final tts = EmaTts.open('$root/$dir', kind, threads: 2);
      final openMs = watch.elapsedMilliseconds;
      for (var i = 0; i < sentences.length; i++) {
        watch.reset();
        final audio = tts.generate(sentences[i]);
        final ms = watch.elapsedMilliseconds;
        final secs = audio.length / EmaTts.sampleRate;
        var peak = 0.0, sum = 0.0;
        for (final v in audio) {
          expect(v.isNaN, isFalse);
          final a = v.abs();
          if (a > peak) peak = a;
          sum += v * v;
        }
        final rms = audio.isEmpty ? 0 : (sum / audio.length);
        // ignore: avoid_print
        print('$dir #$i: ${secs.toStringAsFixed(2)} sn ses, ${ms} ms, tepe ${peak.toStringAsFixed(3)}, '
            'güç ${rms.toStringAsExponential(2)}, açılış $openMs ms');
        expect(secs, greaterThan(1.0));
        expect(secs, lessThan(15.0));
        expect(peak, greaterThan(0.02));
        File('${out.path}/${dir}_$i.wav').writeAsBytesSync(encodeWav(audio, EmaTts.sampleRate));
      }
      // Karşılaştırma için: hazır bir parçayı sabit tohumla üret ve ham haliyle yaz.
      final piece = tts.frontend.encode('merhaba, ben izcan.');
      final fixed = tts.generate('merhaba, ben izcan.', seed: 7);
      File('${out.path}/${dir}_parity.f32').writeAsBytesSync(fixed.buffer.asUint8List());
      File('${out.path}/${dir}_parity.txt').writeAsStringSync('${piece.ids.join(',')}\n');
      tts.free();
    }, skip: env['EMA_MODELS_DIR'] == null || !Directory('${env['EMA_MODELS_DIR']}/$dir').existsSync()
        ? 'EMA_MODELS_DIR/$dir yok'
        : false, timeout: const Timeout(Duration(minutes: 5)));
  }
}
