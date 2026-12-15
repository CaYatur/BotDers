import 'bot_profile.dart';
import 'default_chat.dart';
import 'default_content.dart';

/// Uygulama ilk açıldığında gelen genel (okula özel olmayan) profil.
/// Eski sürümde koda gömülü olan sohbet cevapları buraya, düzenlenebilir veriye taşındı.
///
/// Cevaplarda kullanılabilen yer tutucular:
///   {ad}     botun adı
///   {saat}   şu anki saat (ör. 10:42)
///   {gün}    bugünün adı (ör. Salı)
///   {tarih}  bugünün tarihi (ör. 11 Aralık)
///   {selam}  saate göre "Günaydın" / "İyi günler" / "İyi akşamlar"
BotProfile buildDefaultProfile({String botName = 'BotDers'}) {
  return BotProfile(
    botName: botName,
    conversation: ConversationSettings(
      greetings: [
        '{selam}! Ben {ad}. Ders programını öğrenmek için bana adını söyle!',
        'Merhaba! Ben {ad}, sana yardımcı olmak için buradayım.',
        '{selam}! Ben {ad}. Seni görmek ne güzel!',
      ],
      fallbacks: [
        'Bunu bilmiyorum ama bana "neler yapabilirsin" diye sorabilirsin!',
        'Hmm, onu henüz öğrenmedim. Başka bir şey sor bakalım!',
        'Onu bilmiyorum ama seninle oyun oynayabilirim!',
      ],
      idlePhrases: [
        'Merhaba arkadaşlar! Benimle konuşmak ister misiniz?',
        'Bana bir soru sorabilirsin!',
        'Canın sıkılırsa bana "neler yapabilirsin" diye sor!',
      ],
      wakeWords: [botName],
      wakeReplies: ['Efendim?', 'Seni dinliyorum!', 'Evet, buradayım!'],
      jokes: [
        'Matematik kitabı neden üzgündür? Çünkü çok fazla problemi vardır!',
        'Hangi ders en soğuk? Buz gibi tarih!',
        'Neden bilgisayarlar asla üşümez? Çünkü pencereleri vardır!',
        'En güzel ders hangisi? Müzik, çünkü notları var!',
        'Kalem defteri neden sevmez? Çünkü sürekli üstüne yazıyor!',
        'Öğretmen: Kim cevabı bilir? Tüm sınıf: Arka sıradaki arkadaş!',
      ],
      songRequestWords: ['şarkı söyle', 'şarkı çal', 'müzik çal', 'şarkı aç', 'müzik aç', 'şarkını söyle'],
      facts: defaultFacts(),
      factIntros: defaultFactIntros(),
      touchReactions: defaultTouchReactions(),
      timerStartReplies: defaultTimerStartReplies(),
      timerEndPhrases: defaultTimerEndPhrases(),
    ),
    quiz: defaultQuizQuestions(),
    specialDays: defaultSpecialDays(),
    quickPhrases: defaultQuickPhrases(),
    qa: [
      ...defaultChatQa(),
      QaItem(category: 'Bilgi', questions: ['saat kaç', 'saati söyle'], answers: ['Saat {saat}.'], action: 'none', emotion: 'neutral'),
      QaItem(category: 'Bilgi', questions: ['bugün günlerden ne', 'bugün hangi gün', 'günlerden ne'], answers: [
        'Bugün {gün}!'
      ], emotion: 'neutral'),
      QaItem(category: 'Bilgi', questions: ['bugünün tarihi ne', 'bugün ayın kaçı', 'tarih ne'], answers: [
        'Bugün {tarih}.'
      ], emotion: 'neutral'),
      QaItem(category: 'Bilgi', questions: ['hava nasıl', 'hava durumu'], answers: [
        'Hava durumunu bilemem ama pencereden bakabilirsin!'
      ], emotion: 'thinking'),
      QaItem(category: 'Müzik', questions: ['dur', 'müziği durdur', 'şarkıyı durdur', 'sus'], answers: [
        'Tamam, durdurdum.'
      ], action: 'stopMusic', emotion: 'neutral'),
      ...defaultFeatureQa(),
    ],
  );
}
