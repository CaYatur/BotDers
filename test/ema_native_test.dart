// Yerel onnxruntime ile gerçek denemeler. Yalnızca ortam değişkenleri verilince çalışır:
//
//   ORT_TEST_MODEL=/yol/tiny.onnx     küçük bir deneme modeli (a*2, b+1)
//   EMA_MODELS_DIR=/yol/modeller      içinde ema-lightning, okur-tts, ahenk-cep klasörleri
//   TINY_VOCA_DIR=/yol/tiny-voca     içinde model.onnx
//   EMA_OUT=/yol/cikti                üretilen sesler (wav) ve karşılaştırma dosyaları
//
// Linux'ta LD_LIBRARY_PATH, sherpa_onnx_linux'un libonnxruntime.so klasörünü göstermelidir.
import 'dart:convert';
import 'dart:io';

import 'package:bot_ders/services/ema_tts.dart';
import 'package:bot_ders/services/ort/ort.dart';
import 'package:bot_ders/services/tiny_voca.dart';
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

  test('Tiny-Voca ses birimlerini karşılaştırma için yazar', () {
    final out = Directory(env['EMA_OUT']!)..createSync(recursive: true);
    final lines = <String>[];
    for (final t in g2pSentences) {
      final r = TinyVocaFrontend.phonemize(t);
      lines.add(jsonEncode({'text': t, 'symbols': r?.$1 ?? [], 'stress': r?.$2 ?? []}));
    }
    File('${out.path}/tinyvoca_g2p.jsonl').writeAsStringSync('${lines.join('\n')}\n');
  }, skip: env['EMA_OUT'] == null ? 'EMA_OUT verilmedi' : false);

  for (final (name, voice) in [('tinyvoca_erkek', 0), ('tinyvoca_kadin', 1)]) {
    test('$name gerçek modelle konuşur', () {
      final out = Directory(env['EMA_OUT'] ?? '${Directory.systemTemp.path}/ema_out')..createSync(recursive: true);
      final watch = Stopwatch()..start();
      final tts = TinyVocaTts.open(env['TINY_VOCA_DIR']!, voice: voice);
      final openMs = watch.elapsedMilliseconds;
      for (var i = 0; i < sentences.length; i++) {
        watch.reset();
        final audio = tts.generate(sentences[i]);
        final ms = watch.elapsedMilliseconds;
        final secs = audio.length / TinyVocaTts.sampleRate;
        var peak = 0.0;
        for (final v in audio) {
          expect(v.isNaN, isFalse);
          if (v.abs() > peak) peak = v.abs();
        }
        // ignore: avoid_print
        print('$name #$i: ${secs.toStringAsFixed(2)} sn ses, $ms ms, tepe ${peak.toStringAsFixed(3)}, açılış $openMs ms');
        expect(secs, greaterThan(1.0));
        expect(secs, lessThan(15.0));
        expect(peak, greaterThan(0.02));
        File('${out.path}/${name}_$i.wav').writeAsBytesSync(encodeWav(audio, TinyVocaTts.sampleRate));
      }
      tts.free();
    }, skip: env['TINY_VOCA_DIR'] == null ? 'TINY_VOCA_DIR verilmedi' : false, timeout: const Timeout(Duration(minutes: 5)));
  }
}

/// eSpeak ile karşılaştırılan cümleler (Tiny-Voca'nın kendi ön ucu eSpeak kullanır).
const g2pSentences = [
  'Merhaba, ben İZCAN.',
  'Bugün ilk dersimiz matematik.',
  'Teneffüs bitti, herkes sınıfına dönsün.',
  'Sence gökyüzü neden mavi görünüyor?',
  'Öğretmenimiz kitaplarımızı getirmemizi söyledi.',
  'Ağaçların yaprakları sonbaharda sararır.',
  'Kalemini çantana koymayı unutma!',
  'Güneş doğudan doğar, batıdan batar.',
  'Kedi ile köpek bahçede oynuyor.',
  'Bilgisayar laboratuvarına gidiyoruz.',
  'Dağın tepesinde soğuk bir rüzgâr esiyordu.',
  'Haydi, birlikte şarkı söyleyelim.',
  'Saat on ikide öğle yemeği var.',
  'İstanbul, Türkiye\'nin en kalabalık şehridir.',
  'Kütüphanede sessiz olmalıyız.',
  'Yarın hava güneşli ve sıcak olacak.',
  'Çocuklar, ödevlerinizi yaptınız mı?',
  'Doğum günün kutlu olsun, nice mutlu yıllara!',
  'Kırmızı, sarı ve yeşil renkli balonlar uçuyor.',
  'Uzay boşluğunda ses yayılmaz.',
  'Lütfen sıraya geçin ve sessizce bekleyin.',
  'Kâğıt, makas ve yapıştırıcı getirin.',
  'Hikâyeyi dikkatle dinlediniz mi?',
  'Ben bir robotum ama sizinle konuşmayı çok seviyorum.',
  'Gel, kitap okuyalım.',
  'Annemle babam beni okula getirdi.',
  'Bu soruyu bilen parmak kaldırsın.',
  'Kelebekler çiçeklerden çiçeklere uçar.',
  'Beden eğitimi dersinde top oynadık.',
  'Gözlerini kapat ve derin bir nefes al.',
  'Dünyanın en yüksek dağı Everest dağıdır.',
  'Kardeşimle birlikte resim yapmayı seviyoruz.',
  'Eğer yağmur yağarsa teneffüse çıkmayacağız.',
  'Sınavdan önce iyi uyumalısınız.',
  'Tavşan ile kaplumbağanın yarışını biliyor musunuz?',
  'Geri dönüşüm kutusuna plastik atın.',
  'Bilim insanları uzayı merak ediyor.',
  'Bugün hangi gün, biliyor musun?',
  'Kahvaltıda peynir, zeytin ve yumurta yedim.',
  'Güle güle, yarın görüşürüz!',
  'Arkadaşlarınıza nazik davranmayı unutmayın.',
  'Bahar gelince ağaçlar çiçek açar.',
  'Su donunca buza dönüşür.',
  'Robotlar elektrikle çalışır.',
  'Kütüphaneden aldığınız kitapları cuma günü getirin.',
  'Müzik dersinde yeni bir şarkı öğreneceğiz.',
  'Bir, iki, üç, haydi başlayalım!',
  'Sizce en sevdiğim renk hangisi?',
  'Dişlerinizi günde iki kez fırçalayın.',
  'Okulumuzun bahçesinde büyük bir çınar ağacı var.',
];
