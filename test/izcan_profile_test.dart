import 'dart:convert';
import 'dart:io';

import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/models/default_profile.dart';
import 'package:bot_ders/services/text_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

QaItem? ask(BotProfile p, String input) =>
    bestMatch<QaItem>(input, p.qa.where((q) => q.enabled && q.afterId.isEmpty), (q) => q.questions,
            threshold: p.conversation.matchThreshold)
        ?.item;

void main() {
  final raw = File('profiles/izcan_profil.json').readAsStringSync();
  final p = BotProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  test('İZCAN profili okunuyor', () {
    expect(p.botName, 'İZCAN');
    expect(p.announcements.where((a) => a.enabled).length, 9);
    expect(p.announcements.first.text, startsWith('Haydi arkadaşlar, ders zamanı!'));
    expect(p.songs.single.id, 'iz_akademi_sarkisi');
    expect(p.qa.length, greaterThanOrEqualTo(17));
  });

  test('profil JSON gidiş-dönüş aynı kalıyor', () {
    final again = BotProfile.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(jsonEncode(again.toJson()), jsonEncode(p.toJson()));
    final d = buildDefaultProfile();
    final d2 = BotProfile.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
    expect(jsonEncode(d2.toJson()), jsonEncode(d.toJson()));
  });

  test('her soru kendi cevabını buluyor', () {
    for (final item in p.qa.where((q) => q.enabled && q.afterId.isEmpty)) {
      for (final q in item.questions) {
        final got = ask(p, q);
        expect(got?.id, item.id, reason: '"$q" → ${got?.questions.first}');
      }
    }
  });

  test('farklı söyleyişler ve tanıma hataları', () {
    final cases = {
      'sen kimsin ya': 'izcan_01',
      'Sen kimsin?': 'izcan_01',
      'senin adın ne': 'izcan_02',
      'senin adın nedir': 'izcan_02',
      'kaç yaşındasın sen': 'izcan_03',
      'sen gerçek mi sin': 'izcan_04',
      'sen canlı mısın acaba': 'izcan_05',
      'seni kim yaptı': 'izcan_06',
      'beni seviyor musun izcan': 'izcan_15',
      'şarkı söyleyebiliyor musun': 'izcan_17',
      'sen su içiyormusun': 'izcan_12',
      'yemek yiyor musun': 'izcan_11',
      'güle güle izcan': 'izcan_23',
      'günaydın': 'izcan_19',
    };
    final wrong = <String>[];
    cases.forEach((input, id) {
      final got = ask(p, input);
      if (got?.id != id) wrong.add('$input → ${got?.questions.first}');
    });
    expect(wrong, isEmpty);
  });

  test('ilgisiz cümleler eşleşmiyor', () {
    final wrong = <String>[];
    for (final s in ['bugün hava çok güzel', 'öğretmenim nerede', 'annem beni almaya gelecek', 'top oynayalım mı',
        'ödevimi yapmadım', 'bu ne', 'kalemim kayboldu']) {
      final got = ask(p, s);
      if (got != null) wrong.add('$s → ${got.questions.first}');
    }
    expect(wrong, isEmpty);
  });

  test('saat yazımları düzeltiliyor', () {
    expect(normalizeTime('9.55'), '09:55');
    expect(normalizeTime('09:58'), '09:58');
    expect(normalizeTime('18 55'), '18:55');
  });

  test('isimle uyandırma', () {
    expect(TextMatcher.stripWakeWord('İzcan saat kaç', ['İzcan']), 'saat kaç');
    expect(TextMatcher.stripWakeWord('izcan', ['İzcan']), '');
    expect(TextMatcher.stripWakeWord('bugün hava güzel', ['İzcan']), isNull);
  });
}
