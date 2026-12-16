import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bot_ders/services/mic_capture.dart';
import 'package:bot_ders/services/system_stt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Ses tanıma motoru seçimi', () {
    SttEngineChoice pick({
      String setting = SttEngines.auto,
      bool android = true,
      bool system = true,
      int? ram = 4096,
      bool whisperReady = true,
      bool slow = false,
      bool seda = true,
    }) =>
        decideSttEngine(
          setting: setting,
          android: android,
          systemAvailable: system,
          ramMb: ram,
          strongRamMb: 5500,
          whisperReady: whisperReady,
          whisperSlow: slow,
          sedaSupported: seda,
        );

    test('4 GB tablette Android ses tanıma seçilir', () {
      final c = pick();
      expect(c.engine, SttEngines.system);
      expect(c.reason, contains('4.0 GB'));
    });

    test('Android tanıması yoksa Whisper değil Seda seçilir', () {
      expect(pick(system: false).engine, SttEngines.seda);
    });

    test('ikisi de yoksa Whisper kalır', () {
      expect(pick(system: false, seda: false).engine, SttEngines.whisper);
    });

    test('güçlü tablette Whisper', () {
      expect(pick(ram: 8192).engine, SttEngines.whisper);
    });

    test('güçlü ama hız testinde yavaş kalan tablette hafif motor', () {
      expect(pick(ram: 8192, slow: true).engine, SttEngines.system);
    });

    test('bellek okunamazsa hafif motor', () {
      expect(pick(ram: null).engine, SttEngines.system);
    });

    test('bilgisayarda hep Whisper', () {
      expect(pick(android: false, system: false, ram: 2048).engine, SttEngines.whisper);
      expect(pick(android: false, setting: SttEngines.seda).engine, SttEngines.seda);
    });

    test('elle seçim korunur, olmayan seçenek yerine en yakını gelir', () {
      expect(pick(setting: SttEngines.whisper).engine, SttEngines.whisper);
      expect(pick(setting: SttEngines.system, system: false).engine, SttEngines.seda);
      expect(pick(setting: SttEngines.seda, seda: false).engine, SttEngines.whisper);
      expect(pick(setting: SttEngines.whisper, whisperReady: false).engine, SttEngines.system);
    });
  });

  group('Android tanıması hataları', () {
    test('sessizlik hatası hemen yeniden dinlenir', () {
      expect(systemSttRestartDelayMs(6, 1), 150);
      expect(systemSttRestartDelayMs(7, 3), 150);
    });

    test('art arda hızlı sessizlik hatası aralığı açar', () {
      expect(systemSttRestartDelayMs(6, 5), greaterThan(150));
    });

    test('diğer hatalarda bekleme giderek artar ama 10 sn\'yi geçmez', () {
      final d = [for (var i = 1; i <= 9; i++) systemSttRestartDelayMs(2, i)];
      for (var i = 1; i < d.length; i++) {
        expect(d[i], greaterThanOrEqualTo(d[i - 1]));
      }
      expect(d.last, 10000);
      expect(systemSttRestartDelayMs(8, 1), 1200);
    });

    test('hata açıklamaları Türkçe', () {
      expect(systemSttErrorText(9), 'Mikrofon izni yok');
      expect(systemSttErrorText(13), contains('dil paketi'));
      expect(systemSttNetworkError(2), isTrue);
      expect(systemSttNetworkError(6), isFalse);
    });
  });

  group('Tanıyıcının seçeneklerinden seçim', () {
    test('ad bekleniyorsa adı geçen seçenek alınır', () {
      final r = chooseSttAlternative(
        ['merhaba nasılsın', 'merhaba izcan', 'merhaba is can'],
        wakeNames: ['İZCAN'],
      );
      expect(r, 'merhaba izcan');
    });

    test('sayı bekleniyorsa sayı olan seçenek alınır', () {
      expect(chooseSttAlternative(['yedi mi', '7'], wantNumber: true), anyOf('yedi mi', '7'));
      expect(chooseSttAlternative(['bilmem', 'on iki'], wantNumber: true), 'on iki');
    });

    test('özel bir beklenti yoksa ilki', () {
      expect(chooseSttAlternative(['a b', 'c d']), 'a b');
      expect(chooseSttAlternative(['', '  ', 'x']), 'x');
      expect(chooseSttAlternative(const []), '');
    });
  });

  group('Mikrofon', () {
    test('ayar sırası: önce kullanıcınınki, sonra sade ve 48 kHz, tekrarsız', () {
      final l = MicConfig.fallbacks('voiceRecognition', true);
      expect(l.first, const MicConfig('voiceRecognition', 16000, true));
      expect(l.map((c) => c.rate), contains(48000));
      expect(l.toSet().length, l.length);
      final m = MicConfig.fallbacks('mic', false);
      expect(m.where((c) => c == const MicConfig('mic', 16000, false)).length, 1);
    });

    test('ayar adı okunur', () {
      expect(const MicConfig('mic', 44100, false).label, 'normal mikrofon, 44.1 kHz');
    });

    test('hiç ses gelmezse ya da hep sıfırsa mikrofon çalışmıyor sayılır', () {
      expect(micVerdict(elapsedMs: 1000, samples: 0, nonZero: 0), MicVerdict.wait);
      expect(micVerdict(elapsedMs: 4000, samples: 0, nonZero: 0), MicVerdict.noData);
      expect(micVerdict(elapsedMs: 4000, samples: 64000, nonZero: 0), MicVerdict.silent);
      expect(micVerdict(elapsedMs: 200, samples: 100, nonZero: 3), MicVerdict.ok);
    });

    Float32List sine(int rate, double hz, int n, {int offset = 0}) =>
        Float32List.fromList([for (var i = 0; i < n; i++) math.sin(2 * math.pi * hz * (i + offset) / rate) * 0.5]);

    for (final rate in [48000, 44100]) {
      test('$rate Hz ses parça parça 16 kHz\'e çevrilir', () {
        final r = Resampler16k(rate);
        final out = <double>[];
        var done = 0;
        final n = rate * 2;
        while (done < n) {
          final len = math.min(1234, n - done);
          out.addAll(r.process(sine(rate, 300, len, offset: done)));
          done += len;
        }
        // 2 saniye ses yaklaşık 32000 örnek olmalı.
        expect(out.length, closeTo(32000, 3));
        // 300 Hz'lik ses 16 kHz'de de aynı biçimde olmalı (parça sınırlarında kopma yok).
        double err = 0;
        for (var i = 50; i < out.length - 50; i++) {
          final expected = math.sin(2 * math.pi * 300 * i / 16000) * 0.5;
          err = math.max(err, (out[i] - expected).abs());
        }
        expect(err, lessThan(0.08));
      });
    }

    test('16 kHz ses olduğu gibi geçer', () {
      final r = Resampler16k(16000);
      final x = sine(16000, 200, 160);
      expect(r.process(x), same(x));
    });
  });
}
