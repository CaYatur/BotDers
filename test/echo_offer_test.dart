import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/models/default_profile.dart';
import 'package:bot_ders/services/chat_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('robotun kendi sesi', () {
    const said = ['Hmm, bunu bilmiyorum. Sana bir bilmece sorayım mı?'];

    test('kendi cümlesinin tamamı ya da bir parçası atılıyor', () {
      expect(ChatService.stripEcho('Sana bir bilmece sorayım mı?', said), '');
      expect(ChatService.stripEcho('bir bilmece sorayım mı', said), '');
      expect(ChatService.stripEcho('Hmm bunu bilmiyorum', said), '');
      // Whisper biraz farklı yazsa da
      expect(ChatService.stripEcho('Sana bir bilmece sorayım mu', said), '');
      expect(ChatService.stripEcho('bilmece sorayım mı', said), '');
    });

    test('robotun sesinin arkasından gelen cevap korunuyor', () {
      expect(ChatService.stripEcho('bir bilmece sorayım mı hadi sor', said), 'hadi sor');
      expect(ChatService.stripEcho('sana bir bilmece sorayım mı evet', said), 'evet');
    });

    test('çocuğun kısa cevapları atılmıyor', () {
      for (final h in ['bilmece', 'evet', 'hadi sor', 'bilmece sor', 'sorayım', 'merhaba nasılsın']) {
        expect(ChatService.stripEcho(h, said), h, reason: h);
      }
    });

    test('adını içeren kendi selamı da atılıyor', () {
      const greet = ['Merhaba arkadaşlar! Ben İzcan, İz Akademi\'nin sevimli robot arkadaşıyım.'];
      expect(ChatService.stripEcho('Ben İzcan İz Akademinin sevimli robot', greet), '');
      expect(ChatService.stripEcho('İzcan nasılsın', greet), 'İzcan nasılsın');
    });
  });

  group('öneriye evet', () {
    test('evet sayılanlar', () {
      for (final h in ['Hadi sor', 'hadi sor bakalım', 'Sor bakalım', 'Evet sor', 'Tamam', 'Olur', 'Bilmece',
          'Anlat', 'Hadi', 'Hadi sol', 'Sorabilirsin', 'Helet', 'evet isterim']) {
        expect(ChatService.isOfferYes(h, 'bilmece'), isTrue, reason: h);
      }
    });
    test('evet sayılmayanlar', () {
      for (final h in ['Hayır', 'İstemiyorum', 'Sonra', 'hayır sorma', 'bugün hava çok güzel ve ben okula gittim']) {
        expect(ChatService.isOfferYes(h, 'bilmece'), isFalse, reason: h);
      }
    });
  });

  test('konuşurken dinleme varsayılan kapalı', () {
    final p = buildDefaultProfile(botName: 'İzcan');
    expect(p.feature('listenWhileSpeaking'), isFalse);
    final back = BotProfile.fromJson(p.toJson());
    expect(back.feature('listenWhileSpeaking'), isFalse);
  });
}
