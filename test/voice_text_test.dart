import 'dart:typed_data';

import 'package:bot_ders/models/feature_text.dart';
import 'package:bot_ders/services/wav_encoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WAV', () {
    test('başlık ve örnekler doğru yazılıyor', () {
      final s = Float32List.fromList([0, 0.5, -0.5, 1, -1, 2]);
      final b = encodeWav(s, 22050);
      final d = ByteData.sublistView(b);
      expect(String.fromCharCodes(b.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(b.sublist(8, 12)), 'WAVE');
      expect(d.getUint32(24, Endian.little), 22050);
      expect(d.getUint16(34, Endian.little), 16);
      expect(d.getUint32(40, Endian.little), 12);
      expect(b.length, 44 + 12);
      expect(d.getInt16(44 + 2, Endian.little), 16384);
      expect(d.getInt16(44 + 6, Endian.little), 32767);
      expect(d.getInt16(44 + 10, Endian.little), 32767); // 2.0 kırpılır
    });
  });

  group('Kapalı özellik cümleleri', () {
    bool off(String k) => k != 'scheduleQueries';
    bool on(String k) => true;

    test('özellik açıkken cümle aynen kalır', () {
      const t = 'Anlayamadım. Ders programını öğrenmek istersen adını söyle!';
      expect(FeatureText.clean(t, on), t);
    });

    test('ders programı kapalıyken o cümle atılır', () {
      expect(FeatureText.clean('Anlayamadım. Ders programını öğrenmek istersen adını söyle!', off), 'Anlayamadım.');
      expect(FeatureText.clean('{selam}! Ben {ad}. Ders programını öğrenmek için bana adını söyle!', off), '{selam}! Ben {ad}.');
      expect(FeatureText.clean('Adını söylersen ders programını söylerim. Bana soru da sorabilirsin!', off),
          'Bana soru da sorabilirsin!');
    });

    test('virgüllü cümlede yalnızca o parça çıkar', () {
      expect(FeatureText.clean('Ders programını söyleyebilirim, sorularına cevap verebilirim, şaka da yapabilirim!', off),
          'Sorularına cevap verebilirim ve şaka da yapabilirim!');
    });

    test('tamamen o özellikten bahseden cümle hiç kullanılmaz', () {
      expect(FeatureText.clean('Ders programını öğrenmek için adını söyle!', off), isNull);
    });

    test('ilgisiz cümleler etkilenmez', () {
      expect(FeatureText.clean('Robotlar neden hiç kavga etmez? Çünkü hep aynı programdadırlar!', off),
          'Robotlar neden hiç kavga etmez? Çünkü hep aynı programdadırlar!');
      expect(FeatureText.clean('Mars kırmızı bir gezegendir.', (k) => false), 'Mars kırmızı bir gezegendir.');
    });
  });
}
