// Kötü mikrofon ve gürültüde tanımayı iyileştiren adımların denemesi (ölçüm, onay testi değil).
// Yalnızca ortam değişkenleri verilince çalışır:
//
//   EXP_WAVS=/yol/a.wav,/yol/b.wav    konuşma kayıtları (cümlelere VAD ile bölünür)
//   EXP_NOISE_WAV=/yol/c.wav           arkadan konuşma (sınıf uğultusu) için başka bir kayıt
//   VAD_MODEL=/yol/silero_vad.onnx
//   DENOISE_MODEL=/yol/gtcrn_simple.onnx
//   STT_DIR, STT_PREFIX                 Whisper modeli
//
// Linux'ta LD_LIBRARY_PATH, sherpa_onnx_linux'un .so klasörünü göstermelidir.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bot_ders/services/audio_prep.dart';
import 'package:bot_ders/services/sherpa_worker.dart';
import 'package:bot_ders/services/text_matcher.dart';
import 'package:bot_ders/services/vad_worker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

Float32List load(String path) {
  final w = sherpa.readWave(path);
  return AudioPrep.resample(w.samples, w.sampleRate, 16000);
}

void main() {
  final env = Platform.environment;

  test('kötü mikrofon denemesi', () async {
    sherpa.initBindings();
    final vadModel = env['VAD_MODEL']!;
    final sttDir = env['STT_DIR']!;
    final prefix = env['STT_PREFIX'] ?? 'small';

    // Cümleler
    final utts = <Float32List>[];
    for (final path in env['EXP_WAVS']!.split(',')) {
      final x = load(path);
      final vad = sherpa.VoiceActivityDetector(config: VadWorker.config(vadModel), bufferSizeInSeconds: 120);
      var group = <SpeechSpan>[];
      void close() {
        if (group.isEmpty) return;
        utts.add(SpeechAssembler.assemble(x, 0, group));
        group = [];
      }
      void drain() {
        while (!vad.isEmpty()) {
          final seg = vad.front();
          vad.pop();
          group.add(SpeechSpan(seg.start, seg.samples.length));
          if (SpeechAssembler.voicedMs(group) > 2500) close();
        }
      }
      for (var i = 0; i < x.length; i += 512) {
        vad.acceptWaveform(Float32List.sublistView(x, i, math.min(i + 512, x.length)));
        drain();
      }
      vad.flush();
      drain();
      close();
      vad.free();
    }
    // Arka plan uğultusu: birkaç farklı sesi kaydırarak üst üste koy.
    final noiseSrc = env['EXP_NOISE_WAV']!.split(',').map(load).toList();
    final nLen = noiseSrc.map((e) => e.length).reduce(math.min);
    final chatter = Float32List(nLen);
    for (var j = 0; j < noiseSrc.length; j++) {
      final sh = (j * 37813) % nLen;
      for (var i = 0; i < nLen; i++) {
        chatter[i] += noiseSrc[j][(i + sh) % nLen];
      }
    }

    final rec = SherpaPaths(
      withTts: false, ttsModel: '', ttsTokens: '', espeakDir: '', lengthScale: 1, withStt: true,
      sttEncoder: '$sttDir/$prefix-encoder.int8.onnx',
      sttDecoder: '$sttDir/$prefix-decoder.int8.onnx',
      sttTokens: '$sttDir/$prefix-tokens.txt',
      sttThreads: 4,
    ).createRecognizer();
    String run(Float32List x) {
      final s = rec.createStream();
      s.acceptWaveform(samples: x, sampleRate: 16000);
      rec.decode(s);
      final t = rec.getResult(s).text;
      s.free();
      return TextMatcher.normalize(t);
    }

    final den = env['DENOISE_MODEL'] == null
        ? null
        : sherpa.OfflineSpeechDenoiser(sherpa.OfflineSpeechDenoiserConfig(
            model: sherpa.OfflineSpeechDenoiserModelConfig(
              gtcrn: sherpa.OfflineSpeechDenoiserGtcrnModelConfig(model: env['DENOISE_MODEL']!),
              numThreads: 1,
              debug: false,
            ),
          ));
    Float32List denoise(Float32List x) {
      final r = den!.run(samples: x, sampleRate: 16000);
      return AudioPrep.resample(r.samples, r.sampleRate, 16000);
    }

    final rng = math.Random(11);
    double rms(List<double> v) {
      var e = 0.0;
      for (final x in v) {
        e += x * x;
      }
      return math.sqrt(e / v.length);
    }

    final snr = double.parse(env['EXP_SNR'] ?? '8');
    // Ucuz mikrofon: boğuk, çok kısık (16 bit'e yuvarlanınca ayrıntı kaybolur), sabit kaymalı,
    // 50 Hz vızıltılı, arkada başka konuşmalar ve hışırtı. Gürültü, konuşmaya göre [snr] dB aşağıda.
    Float32List degrade(Float32List x, {required bool child}) {
      final y = child ? AudioPrep.shiftPitch(x, 1.25) : Float32List.fromList(x);
      final off = rng.nextInt(chatter.length - y.length - 1);
      final bab = Float32List.sublistView(chatter, off, off + y.length);
      final k = rms(y) / (rms(bab) * math.pow(10, snr / 20));
      final ry = rms(y);
      final out = Float32List(y.length);
      double prev = 0;
      for (var i = 0; i < y.length; i++) {
        final muffled = (y[i] + prev) / 2;
        prev = y[i];
        var v = muffled + bab[i] * k + (rng.nextDouble() - 0.5) * ry * 0.3;
        v = v * 0.08 + 0.02 * math.sin(2 * math.pi * 50 * i / 16000) + 0.03;
        out[i] = ((v * 32767).roundToDouble() / 32767).clamp(-1.0, 1.0);
      }
      return out;
    }

    double cer(String ref, String hyp) =>
        ref.isEmpty ? 0 : TextMatcher.levenshtein(ref, hyp) / ref.length;

    final pipelines = <String, Float32List Function(Float32List)>{
      'düz': (x) => AudioPrep.prepare(x, 16000),
      if (den != null) 'gürültü temizleme': (x) => AudioPrep.prepare(denoise(x), 16000),
      'perde 0.88': (x) => AudioPrep.prepare(AudioPrep.shiftPitch(x, 0.88), 16000),
      'perde 0.8': (x) => AudioPrep.prepare(AudioPrep.shiftPitch(x, 0.8), 16000),
    };

    for (final child in [if (env['EXP_ONLY_CHILD'] == null) false, true]) {
      final sums = {for (final k in pipelines.keys) k: 0.0};
      for (final u in utts) {
        final ref = run(AudioPrep.prepare(child ? AudioPrep.shiftPitch(u, 1.25) : u, 16000));
        final bad = degrade(u, child: child);
        for (final e in pipelines.entries) {
          final hyp = run(e.value(bad));
          sums[e.key] = sums[e.key]! + cer(ref, hyp);
          if (env['EXP_VERBOSE'] != null) print('${e.key}: $ref | $hyp');
        }
      }
      // ignore: avoid_print
      print('${child ? "çocuk sesi" : "yetişkin sesi"} (${utts.length} cümle), karakter hata oranı: '
          '${sums.entries.map((e) => '${e.key} %${(e.value / utts.length * 100).toStringAsFixed(1)}').join(', ')}');
    }
    rec.free();
    den?.free();
  }, skip: env['EXP_WAVS'] == null ? 'EXP_WAVS verilmedi' : false, timeout: const Timeout(Duration(minutes: 30)));
}
