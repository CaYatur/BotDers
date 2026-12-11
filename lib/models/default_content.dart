import 'bot_profile.dart';

/// Genel profilde ve yeni kurulumda gelen hazır içerik: yarışma soruları,
/// bilmeceler, günün bilgisi, özel günler. Hepsi yönetim panelinden değiştirilebilir.

List<QuizQuestion> defaultQuizQuestions() => [
      QuizQuestion(category: 'Bilgi', question: 'Bir haftada kaç gün vardır?', answers: ['7', 'yedi']),
      QuizQuestion(category: 'Bilgi', question: 'Bir yılda kaç ay vardır?', answers: ['12', 'on iki']),
      QuizQuestion(
          category: 'Bilgi',
          question: 'Türkiye\'nin başkenti neresidir?',
          answers: ['Ankara'],
          explanation: 'Ankara, 13 Ekim 1923\'te başkent oldu.'),
      QuizQuestion(
          category: 'Bilgi',
          question: 'Gökkuşağında kaç renk vardır?',
          answers: ['7', 'yedi'],
          explanation: 'Kırmızı, turuncu, sarı, yeşil, mavi, lacivert ve mor.'),
      QuizQuestion(category: 'Bilgi', question: 'Arıların yaptığı tatlı yiyeceğin adı nedir?', answers: ['bal']),
      QuizQuestion(
          category: 'Bilgi',
          question: 'Dünyanın etrafında dönen gök cismine ne denir?',
          answers: ['Ay'],
          explanation: 'Ay, Dünya\'nın tek doğal uydusudur.'),
      QuizQuestion(category: 'Bilgi', question: 'Bir örümceğin kaç bacağı vardır?', answers: ['8', 'sekiz']),
      QuizQuestion(
          category: 'Bilgi',
          question: 'Bitkiler güneş ışığıyla besin yapar. Bunun için hangi renkteki yapraklarını kullanır?',
          answers: ['yeşil']),
      QuizQuestion(category: 'Bilgi', question: 'Suyun donmuş hâline ne denir?', answers: ['buz']),
      QuizQuestion(category: 'Bilgi', question: 'Bir üçgenin kaç kenarı vardır?', answers: ['3', 'üç']),
      QuizQuestion(
          category: 'Bilgi',
          question: 'İstiklal Marşı\'nın şairi kimdir?',
          answers: ['Mehmet Akif Ersoy', 'Mehmet Akif'],
          explanation: 'İstiklal Marşı 1921\'de kabul edildi.'),
      QuizQuestion(category: 'Bilgi', question: 'En büyük gezegenimiz hangisidir?', answers: ['Jüpiter']),
      QuizQuestion(category: 'Bilmece', question: 'Ağzı var dili yok, konuşur sesi yok. Nedir?', answers: ['kitap']),
      QuizQuestion(category: 'Bilmece', question: 'Yer altında turuncu bir dal. Tavşanlar bayılır. Nedir?', answers: ['havuç']),
      QuizQuestion(category: 'Bilmece', question: 'Gündüz açılır, gece kapanır. Gökte parlar, her yeri ısıtır. Nedir?', answers: ['güneş']),
      QuizQuestion(category: 'Bilmece', question: 'Ayağı var yürümez, sırtı var yorulmaz. Nedir?', answers: ['sandalye', 'masa']),
      QuizQuestion(category: 'Bilmece', question: 'Bir kuyum var, içinde iki kova; biri dolu biri boş. Nedir? İpucu: yüzümüzde.', answers: ['burun']),
      QuizQuestion(category: 'Bilmece', question: 'Kat kat kaftanı, sırma sırma yaprağı. Kesince ağlatır. Nedir?', answers: ['soğan']),
      QuizQuestion(category: 'Bilmece', question: 'Elleri var tutmaz, yüzü var gülmez, durmadan tıkır tıkır yürür. Nedir?', answers: ['saat']),
      QuizQuestion(category: 'Bilmece', question: 'Uçar ama kuş değil, kanadı var tüyü yok. Nedir?', answers: ['uçak', 'kelebek']),
    ];

List<String> defaultFacts() => [
      'Ahtapotların üç kalbi vardır.',
      'Bal hiç bozulmaz. Binlerce yıllık bal bile yenebilir durumda bulunmuştur.',
      'Zürafanın dili 45 santimetre kadar uzun olabilir.',
      'İnsan vücudundaki en küçük kemik kulağımızdadır.',
      'Bir salyangoz üç yıl kadar uyuyabilir.',
      'Kelebekler tadı ayaklarıyla alır.',
      'Güneş ışığının Dünya\'ya ulaşması yaklaşık 8 dakika sürer.',
      'Penguenler kuştur ama uçamazlar, çok iyi yüzerler.',
      'Fillerin hafızası çok güçlüdür; yıllar önce gördükleri arkadaşlarını tanırlar.',
      'Dünya\'daki suyun büyük kısmı tuzludur; içtiğimiz tatlı su çok değerlidir.',
      'Kitap okumak beynimizi tıpkı spor gibi güçlendirir.',
      'Her kar tanesinin şekli birbirinden farklıdır.',
    ];

List<String> defaultFactIntros() => ['Biliyor musun?', 'İlginç bir bilgi:', 'Sana bir şey söyleyeyim:'];

List<String> defaultTouchReactions() => [
      'Hihi, gıdıklandım!',
      'Merhaba! Benimle konuşmak için "{ad}" diye seslenebilirsin.',
      'Dokununca çok mutlu oluyorum!',
      'Ben buradayım! Bana bir soru sor.',
    ];

List<String> defaultTimerStartReplies() => ['Tamam, {sure} sayaç kurdum.', 'Sayacı başlattım: {sure}.'];

List<String> defaultTimerEndPhrases() => ['Süre doldu!', 'Dikkat, süre bitti!'];

List<String> defaultQuickPhrases() => [
      'Merhaba, hoş geldiniz!',
      'Lütfen sessiz olalım.',
      'Koridorda koşmayalım.',
      'Ellerimizi yıkamayı unutmayalım.',
      'Herkese iyi dersler!',
      'Aferin, çok güzel!',
    ];

/// Türkiye'deki millî ve belirli günler. Tarihler "AA-GG" biçimindedir (her yıl).
List<SpecialDay> defaultSpecialDays() => [
      SpecialDay(date: '01-01', message: 'Yeni yılınız kutlu olsun!'),
      SpecialDay(date: '03-18', message: 'Bugün 18 Mart Çanakkale Zaferi ve Şehitleri Anma Günü.'),
      SpecialDay(date: '04-23', message: '23 Nisan Ulusal Egemenlik ve Çocuk Bayramınız kutlu olsun!'),
      SpecialDay(date: '05-19', message: '19 Mayıs Atatürk\'ü Anma, Gençlik ve Spor Bayramınız kutlu olsun!'),
      SpecialDay(date: '08-30', message: '30 Ağustos Zafer Bayramınız kutlu olsun!'),
      SpecialDay(date: '10-29', message: '29 Ekim Cumhuriyet Bayramınız kutlu olsun! Yaşasın Cumhuriyet!'),
      SpecialDay(
          date: '11-10',
          message: 'Bugün 10 Kasım. Ulu Önder Mustafa Kemal Atatürk\'ü saygı, sevgi ve özlemle anıyoruz.'),
      SpecialDay(date: '11-24', message: 'Bütün öğretmenlerimizin Öğretmenler Günü kutlu olsun!'),
    ];

/// Yeni özelliklerin soru-cevap girişleri.
List<QaItem> defaultFeatureQa() => [
      QaItem(category: 'Eğlence', questions: [
        'bana bir bilgi söyle',
        'ilginç bir şey söyle',
        'biliyor musun',
        'bana bir şey öğret',
      ], answers: [], action: 'fact', emotion: 'happy'),
      QaItem(category: 'Bilgi', questions: [
        'bugün özel bir gün mü',
        'bugün ne kutlanıyor',
        'bugün bayram mı',
      ], answers: [
        'Bugün özel bir gün değil ama seninle konuşmak benim için çok özel!'
      ], action: 'specialDay', emotion: 'happy'),
      QaItem(category: 'Eğlence', questions: [
        'sayı tahmin oyunu oynayalım',
        'sayı tut',
        'aklından bir sayı tut',
      ], answers: [], action: 'guess', emotion: 'happy'),
      QaItem(category: 'Bilgi', questions: [
        'bugün kimin doğum günü',
        'bugün doğum günü olan var mı',
      ], answers: [
        'Bugün listemde doğum günü olan kimse yok. Ama herkese mutlu bir gün dilerim!'
      ], action: 'birthday', emotion: 'happy'),
      QaItem(category: 'Bilgi', questions: [
        'duyurular neler',
        'panoda ne yazıyor',
        'bugün duyuru var mı',
      ], answers: [
        'Şu an panoda bir duyuru yok.'
      ], action: 'notice', emotion: 'neutral'),
    ];
