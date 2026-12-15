import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/services/chat_service.dart';
import 'package:bot_ders/services/stt_tuner.dart';
import 'package:bot_ders/services/text_matcher.dart';
import 'package:bot_ders/services/vad_worker.dart';
import 'package:bot_ders/services/voice_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Konuşma bölümlerini birleştirme', () {
    test('kenarlara pay bırakır ve yakın bölümleri birleştirir', () {
      final audio = Float32List(16000 * 10);
      for (var i = 0; i < audio.length; i++) {
        audio[i] = i / audio.length;
      }
      // 2.0–3.0 sn ve 3.2–4.0 sn: aradaki boşluk paylarla kapanır, tek parça olur.
      final out = SpeechAssembler.assemble(audio, 0, const [
        SpeechSpan(32000, 16000),
        SpeechSpan(51200, 12800),
      ]);
      final expected = (64000 + 4800) - (32000 - 4000);
      expect(out.length, expected);
      expect(out.first, closeTo(audio[28000], 1e-6));
    });

    test('uzak bölümlerin arasına kısa sessizlik koyar', () {
      final audio = Float32List(16000 * 10)..fillRange(0, 160000, 0.5);
      final out = SpeechAssembler.assemble(audio, 0, const [
        SpeechSpan(16000, 8000),
        SpeechSpan(96000, 8000),
      ]);
      final one = 8000 + 4000 + 4800;
      expect(out.length, one * 2 + 3200);
      expect(out[one + 100], 0); // aradaki sessizlik
    });

    test('kaydın başı kesilmişse ofseti hesaba katar', () {
      final audio = Float32List(16000 * 2);
      audio[8000] = 1;
      // Bu parça kaydın 5. saniyesinden başlıyor; bölüm 5.5 sn'de.
      final out = SpeechAssembler.assemble(audio, 80000, const [SpeechSpan(88000, 1600)]);
      expect(out.length, 1600 + 4000 + 4800);
      expect(out[4000], 1);
    });

    test('konuşma süresini hesaplar', () {
      expect(SpeechAssembler.voicedMs(const [SpeechSpan(0, 16000), SpeechSpan(20000, 8000)]), 1500);
    });
  });

  group('Hız testine göre model seçimi', () {
    test('bir alt model', () {
      expect(SttTuner.lighterThan('whisper-turbo'), 'whisper-small');
      expect(SttTuner.lighterThan('whisper-small'), 'whisper-base');
      expect(SttTuner.lighterThan('whisper-base'), isNull);
      expect(SttTuner.lighterThan('bilinmeyen'), isNull);
    });

    test('yavaşlık sınırı', () {
      expect(SttTuner.isSlow(5000, 4500), isTrue);
      expect(SttTuner.isSlow(3000, 4500), isFalse);
      expect(SttTuner.benchKey('whisper-small', 2), 'whisper-small@2');
    });
  });

  group('Sesçe eşleştirme', () {
    test('benzer sesleri aynı sayar', () {
      expect(TextMatcher.phonetic('kitap'), TextMatcher.phonetic('gitab'));
      expect(TextMatcher.phonetic('zaman'), TextMatcher.phonetic('saman'));
      expect(TextMatcher.phonetic('dag'), TextMatcher.phonetic('da'));
      expect(TextMatcher.phonetic('bahce'), TextMatcher.phonetic('bace'));
      expect(TextMatcher.phonetic('kalem'), isNot(TextMatcher.phonetic('kilim')));
    });

    test('dolgu sözcüklerini atar', () {
      expect(TextMatcher.dropFillers('sey adin ne'), 'adin ne');
      expect(TextMatcher.dropFillers('hmm'), 'hmm');
    });

    test('evet ve hayır cevaplarını tanır', () {
      for (final t in ['Evet', 'evet onu', 'he', 'aynen', 'ııı evet']) {
        expect(ChatService.isYes(t), isTrue, reason: t);
      }
      for (final t in ['Hayır', 'yok', 'onu değil', 'hayır hayır']) {
        expect(ChatService.isNo(t), isTrue, reason: t);
      }
      expect(ChatService.isYes('bugün hava nasıl olacak acaba'), isFalse);
      expect(ChatService.isNo('evet'), isFalse);
    });
  });

  group('"Bunu mu demek istedin?"', () {
    final p = BotProfile.fromJson(
        jsonDecode(File('profiles/izcan_profil.json').readAsStringSync()) as Map<String, dynamic>);

    test('yanlış duyulmuş soruya yakın bir soru önerir', () {
      final m = ChatService.findNearQa(p, 'senin adın neydi ki');
      expect(m, isNotNull);
      expect(m!.item.id, 'izcan_02');
    });

    test('ilgisiz cümleye bir şey önermez', () {
      expect(ChatService.findNearQa(p, 'dün akşam annemle pazara gittik'), isNull);
    });

    test('tam eşleşen soruyu sormaz (doğrudan cevaplanır)', () {
      expect(ChatService.findNearQa(p, 'Kaç yaşındasın'), isNull);
    });
  });

  group('Whisper çıktısını temizleme', () {
    test('yalnızca gürültü etiketi olan çıktıyı atar', () {
      for (final t in ['Müzik', 'Konuşma sesleri.', 'Arapça konuşuyor', '(Alkış)', 'Müzik jenerik']) {
        expect(VoiceService.cleanWhisperText(t), '', reason: t);
      }
      expect(VoiceService.cleanWhisperText('Müzik dersi ne zaman?'), 'Müzik dersi ne zaman');
    });

    test('takılıp yinelenen sözleri teke indirir', () {
      expect(VoiceService.collapseRepeats('bu bir şeye bu bir şeye bu bir şeye bu bir şeye bu'), 'bu bir şeye');
      expect(VoiceService.collapseRepeats('bu bu bu bu bu bu'), 'bu');
      expect(VoiceService.collapseRepeats('abi ben de abi ben de'), 'abi ben de abi ben de');
      expect(VoiceService.collapseRepeats('merhaba merhaba nasılsın'), 'merhaba merhaba nasılsın');
      expect(VoiceService.collapseRepeats('evet evet evet doğru'), 'evet doğru');
    });
  });
}
