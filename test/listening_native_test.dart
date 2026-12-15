// Akıllı dinleme (Silero VAD) ve ses tanıma süresi için gerçek denemeler.
// Yalnızca ortam değişkenleri verilince çalışır:
//
//   VAD_MODEL=/yol/silero_vad.onnx
//   VAD_WAV=/yol/konusma.wav          içinde tek bir konuşma olan kayıt
//   STT_DIR=/yol/sherpa-onnx-whisper-small   (isteğe bağlı) tanıma ve süre ölçümü
//   STT_PREFIX=small                  dosya adlarının başı (small-encoder.int8.onnx ...)
//
// Linux'ta LD_LIBRARY_PATH, sherpa_onnx_linux'un .so klasörünü göstermelidir.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bot_ders/services/audio_prep.dart';
import 'package:bot_ders/services/sherpa_worker.dart';
import 'package:bot_ders/services/vad_worker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

void main() {
  final env = Platform.environment;

  test('VAD gürültü içindeki konuşmayı ayırır', () async {
    sherpa.initBindings();
    final wave = sherpa.readWave(env['VAD_WAV']!);
    final speech = AudioPrep.resample(wave.samples, wave.sampleRate, 16000);
    final rng = math.Random(3);
    Float32List noise(double sec, double level) {
      final n = Float32List((sec * 16000).round());
      for (var i = 0; i < n.length; i++) {
        n[i] = (rng.nextDouble() - 0.5) * level;
      }
      return n;
    }

    // 1,5 sn uğultu + konuşma + 2 sn uğultu (sınıf gürültüsü gibi, konuşmanın üstünde de var)
    final parts = [noise(1.5, 0.06), speech, noise(2.0, 0.06)];
    final total = parts.fold<int>(0, (a, p) => a + p.length);
    final audio = Float32List(total);
    var pos = 0;
    for (final p in parts) {
      audio.setRange(pos, pos + p.length, p);
      pos += p.length;
    }
    for (var i = 0; i < audio.length; i++) {
      audio[i] = (audio[i] * 0.8 + (rng.nextDouble() - 0.5) * 0.04).clamp(-1.0, 1.0);
    }

    final vad = (await VadWorker.start(env['VAD_MODEL']!))!;
    final spans = <SpeechSpan>[];
    var sawSpeech = false;
    vad.onUpdate = (speaking, s) {
      spans.addAll(s);
      if (speaking) sawSpeech = true;
    };
    vad.begin();
    final watch = Stopwatch()..start();
    for (var i = 0; i < audio.length; i += 1600) {
      vad.feed(Float32List.sublistView(audio, i, math.min(audio.length, i + 1600)));
    }
    spans.addAll(await vad.finish());
    final vadMs = watch.elapsedMilliseconds;
    vad.dispose();

    final speechStart = parts[0].length;
    final speechMs = speech.length * 1000 ~/ 16000;
    final voiced = SpeechAssembler.voicedMs(spans);
    final assembled = SpeechAssembler.assemble(audio, 0, spans);
    // ignore: avoid_print
    print('VAD: ${spans.length} bölüm $spans, konuşma $voiced ms (gerçek $speechMs ms), '
        'gönderilen ${assembled.length * 1000 ~/ 16000} ms / kayıt ${audio.length * 1000 ~/ 16000} ms, '
        'algılama ${vadMs} ms');
    expect(sawSpeech, isTrue);
    expect(spans, isNotEmpty);
    expect(spans.first.start, inInclusiveRange(speechStart - 8000, speechStart + 8000));
    expect(voiced, inInclusiveRange(speechMs * 0.6, speechMs * 1.3));
    expect(assembled.length, lessThan(audio.length));

    final sttDir = env['STT_DIR'];
    if (sttDir == null) return;
    final prefix = env['STT_PREFIX'] ?? 'small';
    final paths = SherpaPaths(
      withTts: false,
      ttsModel: '',
      ttsTokens: '',
      espeakDir: '',
      lengthScale: 1,
      withStt: true,
      sttEncoder: '$sttDir/$prefix-encoder.int8.onnx',
      sttDecoder: '$sttDir/$prefix-decoder.int8.onnx',
      sttTokens: '$sttDir/$prefix-tokens.txt',
      sttThreads: 2,
    );
    final rec = paths.createRecognizer();
    String run(Float32List x) {
      final s = rec.createStream();
      s.acceptWaveform(samples: x, sampleRate: 16000);
      rec.decode(s);
      final t = rec.getResult(s).text;
      s.free();
      return t;
    }

    for (final (name, x) in [
      ('yalnızca konuşma (VAD)', AudioPrep.prepare(assembled, 16000)),
      ('kaydın tamamı', AudioPrep.prepare(audio, 16000)),
    ]) {
      final w = Stopwatch()..start();
      final t = run(x);
      // ignore: avoid_print
      print('$prefix, $name: ${w.elapsedMilliseconds} ms → "$t"');
    }
    rec.free();
  }, skip: env['VAD_MODEL'] == null ? 'VAD_MODEL verilmedi' : false, timeout: const Timeout(Duration(minutes: 5)));
}
