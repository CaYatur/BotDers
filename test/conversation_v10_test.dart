import 'dart:typed_data';

import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/models/default_chat.dart';
import 'package:bot_ders/models/default_profile.dart';
import 'package:bot_ders/services/audio_prep.dart';
import 'package:bot_ders/services/chat_service.dart';
import 'package:bot_ders/services/echo_gate.dart';
import 'package:bot_ders/services/text_matcher.dart';
import 'package:bot_ders/services/voice_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('adla seslenme', () {
    String? rest(String s, {List<String> aliases = const []}) =>
        TextMatcher.stripWakeWord(s, ['İzcan'], aliases: aliases);

    test('ses tanımanın ölçülen yazımları', () {
      expect(rest('İzcan nasılsın'), 'nasılsın');
      expect(rest('Biz can nasılsın'), 'nasılsın');
      expect(rest('Tezcan saat kaç'), 'saat kaç');
      expect(rest('Lizcan saat kaç'), 'saat kaç');
      expect(rest('İzcat merhaba'), 'merhaba');
      expect(rest('Heizcan'), '');
      expect(rest("İzcan'ı seviyorum"), 'seviyorum');
      expect(rest('Bu can merhaba', aliases: ['Bu can']), 'merhaba');
    });

    test('ad geçmeyen cümleler', () {
      expect(rest('bugün hava güzel'), isNull);
      expect(rest('can sıkıldı', aliases: []), isNull);
      expect(rest('sizin evde kedi var mı'), isNull);
    });
  });

  test('kısa sayılar atılmıyor', () {
    expect(VoiceService.usableText('4'), isTrue);
    expect(VoiceService.usableText('a'), isFalse);
  });

  group('sohbet', () {
    final p = buildDefaultProfile(botName: 'İzcan');

    test('"nasılsın" sonrası "ben de iyiyim" bağlamla anlaşılıyor', () {
      final ask = ChatService.findQa(p, 'izcan nasılsın');
      expect(ask?.item.id, 'chat_nasilsin');
      for (final s in ['ben de iyiyim', 'bende iyiyim', 'iyiyim', 'çok iyiyim', 'süperim']) {
        expect(ChatService.findQa(p, s, contextId: 'chat_nasilsin')?.item.id, 'chat_nasilsin_iyi', reason: s);
      }
      expect(ChatService.findQa(p, 'kötüyüm', contextId: 'chat_nasilsin')?.item.id, 'chat_nasilsin_kotu');
      // Bağlam yokken devam maddeleri kullanılmaz.
      expect(ChatService.findQa(p, 'kırmızı'), isNull);
      expect(ChatService.findQa(p, 'kırmızı', contextId: 'chat_renk')?.item.id, 'chat_renk_cevap');
    });

    test('devam maddelerinin üstü var', () {
      final ids = {for (final q in defaultChatQa()) q.id};
      for (final q in defaultChatQa().where((q) => q.afterId.isNotEmpty)) {
        expect(ids.contains(q.afterId), isTrue, reason: q.id);
      }
      expect(ids.length, defaultChatQa().length, reason: 'id tekrar ediyor');
    });

    test('her hazır sohbet kendi sorusunu buluyor', () {
      final wrong = <String>[];
      for (final item in p.qa.where((q) => q.afterId.isEmpty && q.id.startsWith('chat_'))) {
        for (final s in item.questions) {
          final got = ChatService.findQa(p, s)?.item.id;
          if (got != item.id) wrong.add('$s → $got');
        }
      }
      expect(wrong, isEmpty);
    });

    test('hazır sohbetler eklenince eski aynı soru kapatılıyor, silinmiyor', () {
      final old = BotProfile(botName: 'X', qa: [
        QaItem(id: 'eski', questions: ['merhaba'], answers: ['Merhaba!']),
      ]);
      final r = mergeDefaultChat(old);
      expect(r.added, defaultChatQa().length);
      expect(r.disabled, 1);
      expect(old.qa.first.enabled, isFalse);
      expect(mergeDefaultChat(old).added, 0);
    });

    test('neler yapabilirsin soruları', () {
      for (final s in ['neler yapabilirsin', 'izcan ne yapabilirsin', 'seninle ne yapabiliriz', 'ne işe yararsın']) {
        expect(ChatService.isCapabilitiesQuestion(s), isTrue, reason: s);
      }
      expect(ChatService.isCapabilitiesQuestion('bugün ne yedin'), isFalse);
      expect(ChatService.fillList('{liste}. Hangisi?', 'şaka yapabilirim'), 'Şaka yapabilirim. Hangisi?');
      expect(ChatService.fillList('Birlikte {liste}!', 'oyun oynarız'), 'Birlikte oyun oynarız!');
    });

    test('liste soruları oyunu başlatmıyor', () {
      expect(ChatService.isListQuestion('hangi oyunları oynayabilirsin'), isTrue);
      expect(ChatService.isListQuestion('neler biliyorsun şarkı olarak'), isTrue);
      expect(ChatService.isListQuestion('oyun oynayalım'), isFalse);
      expect(ChatService.kindsIn('hangi şarkıları biliyorsun'), contains('şarkı'));
    });

    test('tekrar istekleri', () {
      for (final s in ['tekrar et', 'duymadım', 'görmedim', 'bir daha söyle', 'anlamadım', 'soruyu tekrar et', 'ne dedin']) {
        expect(ChatService.isRepeatRequest(s), isTrue, reason: s);
      }
      expect(ChatService.isRepeatRequest('balık'), isFalse);
    });

    test('konu önerisi satırları', () {
      expect(ChatService.parseOffer('şaka: Sana bir şaka anlatayım mı?'), ('şaka', 'Sana bir şaka anlatayım mı?'));
      expect(ChatService.parseOffer('bilinmeyen: x'), isNull);
      expect(ChatService.parseOffer('şaka:'), isNull);
    });
  });

  test('"çok yaklaştın" eski kayıtlardan temizleniyor', () {
    final g = GameSettings.fromJson({'wrongReplies': ['Olmadı ama çok yaklaştın.', 'Bu sefer olmadı.']});
    expect(g.wrongReplies, ['Bu sefer olmadı.']);
    final g2 = GameSettings.fromJson({'wrongReplies': ['Çok yaklaştın!']});
    expect(g2.wrongReplies, isNotEmpty);
    expect(g2.wrongReplies.any((w) => w.toLowerCase().contains('yaklaştın')), isFalse);
  });

  test('yankı kapısı robotun sesini konuşma saymıyor, araya gireni sayıyor', () {
    final g = EchoGate();
    var t = 0;
    // Robot konuşuyor: mikrofondaki ses zarfın ~0.05 katı.
    for (var i = 0; i < 40; i++) {
      expect(g.add(t, 320, 0.05 * 0.6, 0.6, 0.002), isFalse);
      t += 320;
    }
    expect(g.speechStart, isNull);
    // Çocuk araya giriyor: ses beklenenin çok üstünde, 200 ms'den uzun.
    final start = t;
    for (var i = 0; i < 12; i++) {
      g.add(t, 320, 0.2, 0.6, 0.002);
      t += 320;
    }
    expect(g.speechStart, start);
  });

  test('kısa sesler sessizlikle uzatılıyor', () {
    final x = Float32List(8000);
    final y = AudioPrep.padShort(x, 16000);
    expect(y.length, greaterThan(x.length));
    final long = Float32List(16000 * 3);
    expect(AudioPrep.padShort(long, 16000).length, long.length);
  });

  group('ölçülen yanlış duyulmalar', () {
    final p = buildDefaultProfile(botName: 'İzcan');
    String? id(String h, {String? ctx}) => ChatService.findQa(p, h, contextId: ctx)?.item.id;

    test('sık sözler en yakın bilinen söze yuvarlanıyor', () {
      expect(id('Marhaba'), 'chat_merhaba');
      expect(id('Seydan.'), 'chat_merhaba');
      expect(id('Binaydın'), 'chat_gunaydin');
      expect(id('Basılsın?'), 'chat_nasilsin');
      expect(id('İzcanlısızsın.'), 'chat_nasilsin');
      expect(id('Bendeyim', ctx: 'chat_nasilsin'), 'chat_nasilsin_iyi');
      expect(id('Kötüm.', ctx: 'chat_nasilsin'), 'chat_nasilsin_kotu');
      expect(id('Hadi ne?'), 'chat_adin_ne');
      expect(id('Tanken sin.'), 'chat_adin_ne');
      expect(id('Çaka yap'), 'chat_saka');
      expect(id('Uyun oynayalım'), isNot('chat_merhaba'));
      expect(id('Sepeldim.'), 'chat_sikildim');
    });

    test('evet, hayır ve tekrar istekleri', () {
      for (final h in ['Helet.', 'Hület', 'Sevet', 'Uydur.', 'Tamat']) {
        expect(ChatService.isYes(h), isTrue, reason: h);
      }
      for (final h in ['Hayet.', 'Taya.', 'Ay ya.']) {
        expect(ChatService.isNo(h), isTrue, reason: h);
      }
      for (final h in ['Dekor et.', 'Buyur madem.', 'Duymadan', 'Doymatım']) {
        expect(ChatService.isRepeatRequest(h), isTrue, reason: h);
      }
    });

    test('gerçek cümleler bozulmuyor', () {
      expect(TextMatcher.fixHeard('hadi ne yapalim'), 'hadi ne yapalim');
      expect(TextMatcher.fixHeard('mesela sen ne seversin'), 'mesela sen ne seversin');
      expect(TextMatcher.fixHeard('saka yapar misin'), 'saka yapar misin');
      expect(TextMatcher.fixHeard('ceylan kosuyor'), 'ceylan kosuyor');
      expect(ChatService.isYes('oda'), isFalse);
    });

    test('profilde eklenen düzeltmeler de kullanılıyor', () {
      expect(TextMatcher.fixHeard('zumzum', extra: ['zumzum = merhaba']), 'merhaba');
      final q = buildDefaultProfile(botName: 'İzcan');
      q.conversation.heardFixes = ['zumzum = merhaba'];
      expect(ChatService.findQa(q, 'zumzum')?.item.id, 'chat_merhaba');
      final back = BotProfile.fromJson(q.toJson());
      expect(back.conversation.heardFixes, ['zumzum = merhaba']);
    });
  });
}
