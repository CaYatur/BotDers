import 'bot_profile.dart';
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
      ],
      fallbacks: [
        'Hmm, anlayamadım. Tekrar söyler misin?',
        'Bunu bilmiyorum ama başka bir şey sorabilirsin!',
        'Anlayamadım. Ders programını öğrenmek istersen adını söyle!',
      ],
      idlePhrases: [
        'Merhaba arkadaşlar! Benimle konuşmak ister misiniz?',
        'Bana bir soru sorabilirsin!',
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
      QaItem(category: 'Selamlaşma', questions: [
        'merhaba', 'selam', 'selamlar', 'hey', 'merhabalar'
      ], answers: [
        'Merhaba! Sana nasıl yardımcı olabilirim?',
        'Selam! Ben {ad}, tanıştığıma sevindim!',
      ]),
      QaItem(category: 'Selamlaşma', questions: ['günaydın'], answers: [
        'Günaydın! Bugün güzel bir gün olacak.',
        'Günaydın! Derslerine bakalım mı?',
      ]),
      QaItem(category: 'Selamlaşma', questions: ['iyi günler'], answers: ['İyi günler! Sana nasıl yardımcı olabilirim?']),
      QaItem(category: 'Selamlaşma', questions: ['iyi akşamlar'], answers: ['İyi akşamlar!']),
      QaItem(category: 'Selamlaşma', questions: ['iyi geceler'], answers: ['İyi geceler, iyi uykular!'], emotion: 'sleeping'),
      QaItem(category: 'Selamlaşma', questions: [
        'nasılsın', 'naber', 'ne haber', 'nasıl gidiyor', 'napıyorsun'
      ], answers: [
        'İyiyim, teşekkür ederim! Sen nasılsın?',
        'Çok iyiyim! Seninle konuşmak güzel.',
      ]),
      QaItem(category: 'Selamlaşma', questions: [
        'güle güle', 'hoşça kal', 'görüşürüz', 'bay bay', 'hoşçakal'
      ], answers: [
        'Güle güle! İyi günler!',
        'Hoşça kal! Yine beklerim!',
      ]),
      QaItem(category: 'Selamlaşma', questions: ['teşekkür ederim', 'teşekkürler', 'sağ ol', 'sağol'], answers: [
        'Rica ederim!',
        'Ne demek, her zaman buradayım!',
      ]),
      QaItem(category: 'Ben kimim', questions: ['sen kimsin', 'adın ne', 'sen nesin'], answers: [
        'Ben {ad}! Sana yardımcı olan sevimli bir robotum.',
      ]),
      QaItem(category: 'Ben kimim', questions: [
        'ne yapabilirsin', 'neler yapabilirsin', 'ne işe yararsın'
      ], answers: [
        'Ders programını söyleyebilirim, sorularına cevap verebilirim, şaka da yapabilirim!',
      ]),
      QaItem(category: 'Ben kimim', questions: ['kaç yaşındasın', 'yaşın kaç'], answers: [
        'Ben bir robotum, insanlar gibi yaş almıyorum!',
      ]),
      QaItem(category: 'Eğlence', questions: [
        'şaka yap', 'fıkra anlat', 'beni güldür', 'espri yap', 'komik bir şey söyle'
      ], answers: [], action: 'joke', emotion: 'laughing'),
      QaItem(category: 'Eğlence', questions: [
        'çok iyisin', 'harikasın', 'süpersin', 'aferin', 'çok tatlısın'
      ], answers: [
        'Çok teşekkür ederim! Sen de harikasın!',
        'Utandım ama çok mutlu oldum!',
      ], emotion: 'love'),
      QaItem(category: 'Eğlence', questions: ['sıkıldım', 'canım sıkılıyor'], answers: [
        'Sıkılma! İstersen sana bir şaka yapayım, "şaka yap" de!',
      ]),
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
      QaItem(category: 'Yardım', questions: ['yardım', 'nasıl kullanılır', 'sana ne sorabilirim'], answers: [
        'Adını söylersen ders programını söylerim. Bana soru da sorabilirsin!',
      ]),
      QaItem(category: 'Müzik', questions: ['dur', 'müziği durdur', 'şarkıyı durdur', 'sus'], answers: [
        'Tamam, durdurdum.'
      ], action: 'stopMusic', emotion: 'neutral'),
      ...defaultFeatureQa(),
    ],
  );
}
