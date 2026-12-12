import 'package:bot_ders/services/ema_tts.dart';
import 'package:bot_ders/services/model_service.dart';
import 'package:bot_ders/services/tr_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TurkishText', () {
    test('sayıları yazıya çevirir', () {
      expect(TurkishText.number(0), 'sıfır');
      expect(TurkishText.number(7), 'yedi');
      expect(TurkishText.number(100), 'yüz');
      expect(TurkishText.number(1000), 'bin');
      expect(TurkishText.number(1100), 'bin yüz');
      expect(TurkishText.number(2026), 'iki bin yirmi altı');
      expect(TurkishText.number(345678), 'üç yüz kırk beş bin altı yüz yetmiş sekiz');
      expect(TurkishText.number(1000000), 'bir milyon');
      expect(TurkishText.number(-4), 'eksi dört');
    });

    test('sıra sayıları', () {
      expect(TurkishText.ordinal(1), 'birinci');
      expect(TurkishText.ordinal(4), 'dördüncü');
      expect(TurkishText.ordinal(21), 'yirmi birinci');
      expect(TurkishText.ordinal(100), 'yüzüncü');
    });

    test('saat, tarih, yüzde ve ondalık', () {
      expect(TurkishText.normalize('Ders 09.55 te başlıyor'), 'Ders dokuz elli beş te başlıyor');
      expect(TurkishText.normalize('Saat 14:05'), 'Saat on dört sıfır beş');
      expect(TurkishText.normalize('Saat 10.00 oldu'), 'Saat on oldu');
      expect(TurkishText.normalize('15.10.2026 günü'), 'on beş ekim iki bin yirmi altı günü');
      expect(TurkishText.normalize('%50 indirim'), 'yüzde elli indirim');
      expect(TurkishText.normalize('3,5 kilo'), 'üç virgül beş kilo');
      expect(TurkishText.normalize('1.250.000 kişi'), 'bir milyon iki yüz elli bin kişi');
      expect(TurkishText.normalize('3. sınıf'), 'üçüncü sınıf');
      expect(TurkishText.normalize("5'te buluşalım"), "beş'te buluşalım");
      expect(TurkishText.normalize('Fiyatı 20 TL.'), 'Fiyatı yirmi lira.');
      expect(TurkishText.normalize('Hava 21°C'), 'Hava yirmi bir derece');
    });

    test('sayısız metne dokunmaz', () {
      expect(TurkishText.normalize('Merhaba, ben İZCAN!'), 'Merhaba, ben İZCAN!');
    });
  });

  group('EmaFrontend', () {
    final ema = EmaFrontend(EmaFrontend.emaSymbols);
    final okur = EmaFrontend(EmaFrontend.okurSymbols);

    test('harf tabloları modellerle aynı', () {
      expect(EmaFrontend.emaSymbols.length, 49);
      expect(EmaFrontend.okurSymbols.length, 52);
      expect(EmaFrontend.emaSymbols.indexOf('ş'), 48);
      expect(EmaFrontend.okurSymbols.indexOf('û'), 51);
    });

    test('Türkçe küçük harf ve bilinmeyen karakterler', () {
      expect(ema.alphabet('İZCAN ILIK'), 'izcan ılık');
      expect(ema.alphabet('Café — “güzel”…'), 'cafe - "güzel"...');
      expect(ema.alphabet('Merhaba 😀 dünya'), 'merhaba dünya');
      expect(ema.alphabet('hâlâ'), 'hala');
      expect(okur.alphabet('hâlâ'), 'hâlâ');
    });

    test('ön işlem sayıları da okur', () {
      expect(ema.prepare('Saat 09.55!'), 'saat dokuz elli beş!');
    });

    test('parçalara böler ve sonuna nokta koyar', () {
      expect(EmaFrontend.chunk('merhaba', 1), [('merhaba.', 0.0)]);
      final long = List.filled(60, 'kelime').join(' ');
      final pieces = EmaFrontend.chunk('$long. $long', 1);
      expect(pieces.length, greaterThan(1));
      for (final (p, _) in pieces) {
        expect(p.length, lessThanOrEqualTo(181));
        expect(p.endsWith('.'), isTrue);
      }
      expect(pieces.last.$2, 0.0);
    });

    test('kelime çizelgesi', () {
      final p = ema.encode('ab cd.');
      expect(p.ids, [17, 18, 2, 19, 20, 12]);
      expect(p.cw, [0, 0, 0, 1, 1, 1]);
      expect(p.wstart, [0, 0, 0, 3, 3, 3]);
      expect(p.words, 2);
    });
  });

  group('EmaTimeline', () {
    test('kelime başına yuvarlama, en az bir kare', () {
      final t = EmaTimeline.plan([0.2, 0.2, 2.5, 1.0], [0, 0, 1, 1], 1);
      expect(t.fw, [0, 1, 1, 1, 1]);
      expect(t.fp.first, 0.0);
      expect(t.fp.sublist(1), [0.0, 0.25, 0.5, 0.75]);
    });

    test('hız süreleri kısaltır', () {
      final slow = EmaTimeline.plan([4, 4], [0, 1], 1);
      final fast = EmaTimeline.plan([4, 4], [0, 1], 2);
      expect(slow.frames, 8);
      expect(fast.frames, 4);
    });

    test('Okur: toplam üzerinden yuvarlama', () {
      final t = EmaTimeline.plan([0.4, 0.4, 0.4], [0, 1, 2], 1, cumulative: true);
      // toplamlar 0.4, 0.8, 1.2 → 0, 1, 1: kareler 0, 1, 0
      expect(t.fw, [1]);
    });

    test('çift sayıya yuvarlama', () {
      expect(EmaTimeline.roundHalfEven(2.5), 2);
      expect(EmaTimeline.roundHalfEven(3.5), 4);
      expect(EmaTimeline.roundHalfEven(2.6), 3);
    });
  });

  test('gürültü tekrarlanabilir ve normal dağılımlı', () {
    final a = EmaNoise(42).fill(20000);
    final b = EmaNoise(42).fill(20000);
    expect(a, b);
    final mean = a.reduce((x, y) => x + y) / a.length;
    final variance = a.map((x) => (x - mean) * (x - mean)).reduce((x, y) => x + y) / a.length;
    expect(mean.abs(), lessThan(0.05));
    expect(variance, closeTo(1, 0.05));
  });

  test('harf okuyan sesler listede ve dosyaları tanımlı', () {
    for (final id in ['tr_TR-okur', 'tr_TR-ema-lightning', 'tr_TR-ahenk-cep']) {
      final m = ModelService.availableTtsModels.firstWhere((m) => m.id == id);
      expect(m.isLetterVoice, isTrue);
      expect(m.isRawPiper, isFalse);
      expect(m.files.keys.toSet(), EmaVoiceFiles.of(EmaVoiceFiles.kindOf(m.engine)!).toSet());
      expect(ModelService.ttsPreference, contains(id));
    }
    final neseli = ModelService.availableTtsModels.firstWhere((m) => m.id == 'tr_TR-ahenk-cep-neseli');
    expect(neseli.baseModelId, 'tr_TR-ahenk-cep');
    expect(neseli.speakerId, 3);
    expect(ModelService.recommendedTtsId, 'tr_TR-dfki-medium');
  });
}
