import 'dart:convert';
import 'dart:io';

import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/services/chat_service.dart';
import 'package:bot_ders/services/text_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

/// Çocukların farklı söyleyişleri ve ses tanımanın tipik hataları.
/// Değer null ise robot bunu bir soru-cevapla eşleştirmemeli ("anlamadım" demeli).
const cases = <String, String?>{
  'şaka anlat': 'izcan_29',
  'bana şaka yapar mısın': 'izcan_29',
  'bir fıkra anlatır mısın': 'izcan_29',
  'izcan bana bir şaka anlat': 'izcan_29',
  'saat kaç oldu': 'izcan_27',
  'şimdi saat kaç': 'izcan_27',
  'izcan saat kaç': 'izcan_27',
  'saat kac': 'izcan_27',
  'sen kaç yaşındasın izcan': 'izcan_03',
  'senin ismin ne': 'izcan_02',
  'adın neydi': 'izcan_02',
  'kimsin sen ya': 'izcan_01',
  'sen kim sin': 'izcan_01',
  'selamlar': 'izcan_18',
  'beni seviyormusun': 'izcan_15',
  'teşekkürler izcan': 'izcan_26',
  'sağ olasın': 'izcan_26',
  'şarkı söyler misin': 'izcan_17',
  'müziği durdur': 'izcan_30',
  'bugün hangi gündeyiz': 'izcan_28',
  'nasıl gidiyor izcan': 'izcan_24',
  'na ber': 'izcan_24',
  'hoşça kal izcan': 'izcan_23',
  'günaydın iz can': 'izcan_19',
  'bana ilginç bir bilgi söyle': 'sc_hozn4rxreb',
  'aklından sayı tut': 'sc_hozn4rxreh',
  'bugün kimin doğum günü var': 'sc_hozn4rxren',
  'senin bir arkadaşın var mı': 'izcan_14',
  'sen uyur musun': 'izcan_10',
  // Eşleşmemesi gerekenler
  'bugün okulda resim yaptık': null,
  'kedimin adı pamuk': null,
  'annem beni almaya gelecek': null,
  'yarın parka gideceğiz': null,
};

void main() {
  final raw = File('profiles/izcan_profil.json').readAsStringSync();
  final p = BotProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  test('çocukların farklı söyleyişlerini doğru anlıyor', () {
    final wrong = <String>[];
    cases.forEach((input, want) {
      final m = ChatService.findQa(p, input);
      if (m?.item.id != want) {
        wrong.add('"$input" → ${m?.item.id} (${m == null ? '-' : (m.score * 100).round()}) beklenen $want');
      }
    });
    // ignore: avoid_print
    print('Yanlış: ${wrong.length}/${cases.length}\n${wrong.join('\n')}');
    expect(wrong, isEmpty);
  });

  test('"tekrar et" ve "bir tane daha" isteklerini ayırt ediyor', () {
    for (final s in ['tekrar eder misin', 'ne dedin', 'Anlamadım.', 'bir daha söyler misin', 'tekrar et izcan']) {
      expect(ChatService.isRepeatRequest(s), isTrue, reason: s);
      expect(ChatService.isMoreRequest(s), isFalse, reason: s);
    }
    for (final s in ['bir tane daha', 'Bir daha!', 'başka', 'bir tane daha anlat', 'devam et']) {
      expect(ChatService.isMoreRequest(s), isTrue, reason: s);
      expect(ChatService.isRepeatRequest(s), isFalse, reason: s);
    }
    for (final s in ['bana bir şaka yap', 'saat kaç', 'oyunu bitir']) {
      expect(ChatService.isRepeatRequest(s), isFalse, reason: s);
      expect(ChatService.isMoreRequest(s), isFalse, reason: s);
    }
    // Oyunda profilden gelen ek sözler
    expect(ChatService.isRepeatRequest('soru neydi', extra: p.games.repeatWords), isTrue);
  });
}
