import 'face_config.dart';

List<String> _strList(dynamic v) =>
    v is List ? v.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList() : <String>[];
List<int> _intList(dynamic v) =>
    v is List ? v.whereType<num>().map((e) => e.toInt()).toList() : <int>[];
double _d(dynamic v, double def) => v is num ? v.toDouble() : def;
int _i(dynamic v, int def) => v is num ? v.toInt() : def;
bool _b(dynamic v, bool def) => v is bool ? v : def;
String _s(dynamic v, String def) => v is String ? v : def;

String newId([String prefix = 'id']) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

/// Açılıp kapatılabilen özellikler. Anahtarlar profil dosyasında da aynen kullanılır.
class FeatureInfo {
  final String key;
  final String title;
  final String description;
  final bool defaultValue;
  const FeatureInfo(this.key, this.title, this.description, this.defaultValue);
}

const List<FeatureInfo> allFeatures = [
  FeatureInfo('scheduleQueries', 'Ders programı soruları',
      'Öğrenci adını söyleyince dersini, sıradaki dersi, bitiş saatini söyler.', true),
  FeatureInfo('qa', 'Soru-cevap ve sohbet',
      'Soru-cevap listesindeki sorulara cevap verir (selamlaşma, şaka, saat vb.).', true),
  FeatureInfo('autoListen', 'Sürekli dinleme',
      'Konuşması bitince kendiliğinden tekrar dinlemeye başlar.', true),
  FeatureInfo('wakeWord', 'İsimle uyandırma',
      'Sadece adı söylenince (ör. "İzcan, ...") cevap verir. Kalabalık ve gürültülü yerler için.', false),
  FeatureInfo('fallbackReply', 'Anlamayınca cevap ver',
      'Hiçbir şey eşleşmezse "anlayamadım" gibi bir cevap verir. Gürültülü yerde kapatılabilir.', true),
  FeatureInfo('wakeHint', 'Adı duyulmayınca ekranda uyar',
      'İsimle uyandırma açıkken biri konuşur ama adı duyulmazsa ekranda "Benimle konuşmak için önce adımı söyle" yazar. Ekranın üstünde robotun adını mı beklediği yoksa dinlediği mi görünür.', true),
  FeatureInfo('listenWhileSpeaking', 'Konuşurken de dinle',
      'Robot konuşurken de mikrofonu açık tutar; çocuk robotun sözünü bitirmesini beklemeden cevap verebilir. '
      'Hoparlör mikrofona yakınsa robot kendi sesini duyabilir, bu yüzden kapalı gelir. Robotun kendi sözleri yine de ayıklanır.', false),
  FeatureInfo('askRepeat', 'Duyup anlayamayınca tekrar iste',
      'Biri konuştu ama ne dediği çıkarılamadıysa "Bir daha söyler misin?" der. Böylece çocuk cevapsız kalmaz.', true),
  FeatureInfo('smartListening', 'Akıllı dinleme',
      'Konuşmayı sınıf gürültüsünden ayırır; konuşma bitince hemen cevap verir ve ses tanımaya yalnızca konuşulan kısmı gönderir.', true),
  FeatureInfo('didYouMean', '"Bunu mu demek istedin?" diye sor',
      'Cümle bir soruya tam benzemiyor ama yakınsa, cevap vermeden önce "Bunu mu demek istedin?" diye sorar; "evet" denirse cevaplar.', true),
  FeatureInfo('announcements', 'Zamanlı duyurular',
      'Belirlenen saatlerde duyuru yapar veya şarkı çalar.', true),
  FeatureInfo('music', 'Müzik / şarkı',
      'Şarkı çalabilir ("şarkı söyle" denince veya zamanlı).', true),
  FeatureInfo('startupGreeting', 'Açılış selamı', 'Uygulama açılınca selam verir.', true),
  FeatureInfo('idleChatter', 'Boşta kendiliğinden konuşma',
      'Uzun süre kimse konuşmazsa ara ara çocukları sohbete davet eder.', false),
  FeatureInfo('sleepSchedule', 'Mesai dışı uyku',
      'Çalışma saatleri dışında uyur: dinlemez, konuşmaz, ekran kararır.', false),
  FeatureInfo('subtitles', 'Altyazı', 'Robotun söylediği cümleyi yüzün altında yazar.', true),
  FeatureInfo('touchToTalk', 'Dokununca dinle',
      'Yüze dokununca dinlemeye başlar (çalan şarkıyı da durdurur).', true),
  FeatureInfo('clock', 'Saat göster', 'Ekranın köşesinde saati gösterir.', false),
  FeatureInfo('remotePanel', 'Uzaktan yönetim paneli',
      'Aynı Wi-Fi ağındaki bir bilgisayar veya telefondan tarayıcıyla yönetim.', false),
  FeatureInfo('quiz', 'Bilgi yarışması ve bilmeceler',
      '"Yarışma yapalım" veya "bilmece sor" denince soru sorar, cevabı kontrol eder, puan söyler. Matematik soruları kendisi üretir.', true),
  FeatureInfo('facts', 'Günün bilgisi',
      '"Bana bir bilgi söyle" denince ilginç bir bilgi anlatır; boşta konuşurken de ara ara bilgi verir.', true),
  FeatureInfo('specialDays', 'Özel günler ve tatiller',
      'Özel günlerde (23 Nisan, doğum günü vb.) selamına mesaj ekler veya belirlenen saatte söyler. Tatil günlerinde duyuru yapmaz.', true),
  FeatureInfo('timer', 'Sayaç',
      '"5 dakika sayaç kur" denince ekranda geri sayım gösterir, süre bitince haber verir. Etkinlikler için.', true),
  FeatureInfo('touchReactions', 'Dokunma tepkileri',
      'Yüzün ortasına basılı tutulunca sevinir ve tatlı bir cümle söyler.', true),
  FeatureInfo('presenceCamera', 'Kamerayla gelen-gideni selamla',
      'Tabletin ön kamerasıyla önüne biri gelince selam verir. Sadece "yüz var mı" bilgisi kullanılır; görüntü kaydedilmez, gönderilmez.', false),
  FeatureInfo('presenceSensor', 'Sensörle gelen-gideni selamla',
      'Hareket sensörü (ör. ESP32 + PIR) yerel ağdan haber verince selam verir. İki sensörle gelen/giden ayırt edilir.', false),
  FeatureInfo('scheduleAnnouncements', 'Ders saatlerinden otomatik anons',
      'Ders programındaki ders başlangıçlarından önce ve teneffüste kendiliğinden anons yapar.', false),
  FeatureInfo('questionLog', 'Anlaşılmayan soruları kaydet',
      'Cevap veremediği cümleleri ve günlük istatistikleri tutar; yönetimden tek dokunuşla soru-cevaba eklenir.', true),
  FeatureInfo('guessGame', 'Sayı tahmin oyunu',
      '"Sayı tahmin oyunu oynayalım" denince aklından bir sayı tutar, "daha büyük / daha küçük" diye yol gösterir.', true),
  FeatureInfo('birthdays', 'Doğum günleri',
      'Listedeki kişilerin doğum gününde kutlama yapar; yüzüne parti şapkası takar, konfeti yağar.', true),
  FeatureInfo('noiseWarning', 'Gürültü uyarısı',
      'Ortam uzun süre çok gürültülüyse kibarca sessiz olmayı hatırlatır. Sürekli dinleme açıkken çalışır.', false),
  FeatureInfo('noticeBoard', 'Ekran panosu',
      'Robot boştayken ekranın altında sırayla kısa yazılar gösterir (günün menüsü, duyurular).', false),
  FeatureInfo('idleExpressions', 'Boşta mimikler',
      'Boşta dururken ara ara göz kırpar, gülümser, düşünür; daha canlı görünür.', true),
];

/// Zamanlı duyuru (ör. 09:55'te "Haydi arkadaşlar, ders zamanı!").
class Announcement {
  String id;
  String label;
  String time; // "HH:mm"
  List<int> days; // 1=Pazartesi .. 7=Pazar
  String type; // speak, music, both
  String text;
  String songId;
  int repeat;
  int gapSeconds;
  bool enabled;

  Announcement({
    String? id,
    this.label = '',
    this.time = '09:00',
    List<int>? days,
    this.type = 'speak',
    this.text = '',
    this.songId = '',
    this.repeat = 1,
    this.gapSeconds = 3,
    this.enabled = true,
  })  : id = id ?? newId('dyr'),
        days = days ?? [1, 2, 3, 4, 5];

  int get minuteOfDay {
    final p = time.split(':');
    if (p.length != 2) return -1;
    return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'time': time,
        'days': days,
        'type': type,
        'text': text,
        'songId': songId,
        'repeat': repeat,
        'gapSeconds': gapSeconds,
        'enabled': enabled,
      };

  factory Announcement.fromJson(Map<String, dynamic> j) => Announcement(
        id: _s(j['id'], newId('dyr')),
        label: _s(j['label'], ''),
        time: normalizeTime(_s(j['time'], '09:00')),
        days: j['days'] == null ? null : _intList(j['days']).where((d) => d >= 1 && d <= 7).toList(),
        type: _s(j['type'], 'speak'),
        text: _s(j['text'], ''),
        songId: _s(j['songId'], ''),
        repeat: _i(j['repeat'], 1).clamp(1, 10),
        gapSeconds: _i(j['gapSeconds'], 3).clamp(0, 120),
        enabled: _b(j['enabled'], true),
      );
}

/// "9.55", "09:55", "9:5" gibi yazımları "09:55" yapar.
String normalizeTime(String raw) {
  final p = raw.trim().split(RegExp(r'[:.\s]'));
  if (p.length < 2) return '09:00';
  final h = (int.tryParse(p[0]) ?? 9).clamp(0, 23);
  final m = (int.tryParse(p[1]) ?? 0).clamp(0, 59);
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// Çalınabilir şarkı. Dosya uygulamanın kendi "songs" klasöründe saklanır.
class Song {
  String id;
  String name;
  String file; // songs klasöründeki dosya adı; boşsa henüz yüklenmemiş
  List<String> keywords; // "şarkı söyle" dışında bu şarkıyı çağıran sözler

  Song({String? id, this.name = '', this.file = '', List<String>? keywords})
      : id = id ?? newId('sarki'),
        keywords = keywords ?? [];

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'file': file, 'keywords': keywords};

  factory Song.fromJson(Map<String, dynamic> j) => Song(
        id: _s(j['id'], newId('sarki')),
        name: _s(j['name'], 'Şarkı'),
        file: _s(j['file'], ''),
        keywords: _strList(j['keywords']),
      );
}

/// Soru-cevap kalemi: birkaç soru söylenişi, birkaç cevap, isteğe bağlı eylem ve yüz ifadesi.
class QaItem {
  String id;
  String category;
  List<String> questions;
  List<String> answers;
  String action; // none, playSong, stopMusic, tellTime, tellDate, tellDay, joke, sleep, wake
  String actionArg; // ör. şarkı id'si
  String emotion; // Emotion adı
  bool enabled;

  /// Boş değilse bu cevap yalnızca hemen önce verilen cevaptan sonra geçerlidir
  /// (ör. "Nasılsın?" → "İyiyim" / "Kötüyüm"). Önceki maddenin id'si.
  String afterId;

  QaItem({
    String? id,
    this.category = 'Genel',
    List<String>? questions,
    List<String>? answers,
    this.action = 'none',
    this.actionArg = '',
    this.emotion = 'happy',
    this.enabled = true,
    this.afterId = '',
  })  : id = id ?? newId('sc'),
        questions = questions ?? [],
        answers = answers ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'questions': questions,
        'answers': answers,
        'action': action,
        if (actionArg.isNotEmpty) 'actionArg': actionArg,
        'emotion': emotion,
        'enabled': enabled,
        if (afterId.isNotEmpty) 'afterId': afterId,
      };

  factory QaItem.fromJson(Map<String, dynamic> j) => QaItem(
        id: _s(j['id'], newId('sc')),
        category: _s(j['category'], 'Genel'),
        questions: _strList(j['questions']),
        answers: _strList(j['answers']),
        action: _s(j['action'], 'none'),
        actionArg: _s(j['actionArg'], ''),
        emotion: _s(j['emotion'], 'happy'),
        enabled: _b(j['enabled'], true),
        afterId: _s(j['afterId'], ''),
      );

  static const Map<String, String> actionLabels = {
    'none': 'Eylem yok',
    'capabilities': 'Neler yapabildiğini anlat (açık özelliklerden)',
    'playSong': 'Şarkı çal',
    'stopMusic': 'Müziği durdur',
    'tellTime': 'Saati söyle',
    'tellDate': 'Tarihi söyle',
    'tellDay': 'Günü söyle',
    'joke': 'Şaka listesinden şaka yap',
    'sleep': 'Uyku moduna geç',
    'wake': 'Uyan',
    'quiz': 'Bilgi yarışması başlat',
    'riddle': 'Bilmece sor',
    'math': 'Matematik sorusu sor',
    'fact': 'Günün bilgisini söyle',
    'timer': 'Sayaç kur (dakika: ek bilgi veya cümleden)',
    'cancelTimer': 'Sayacı iptal et',
    'specialDay': 'Bugünün özel gününü söyle',
    'guess': 'Sayı tahmin oyunu başlat',
    'countdown': 'Geri sayım (ek bilgi: yyyy-AA-GG; cevapta {kalan})',
    'birthday': 'Bugün doğum günü olanları söyle',
    'notice': 'Ekran panosundaki yazıları oku',
  };
}

/// Konuşma ve dinleme ile ilgili ayarlar.
class ConversationSettings {
  List<String> greetings;
  List<String> fallbacks;
  List<String> idlePhrases;
  int idleIntervalMin;
  List<String> wakeWords;
  List<String> wakeReplies;
  int sessionSeconds;
  double matchThreshold;
  double micThresholdDb;
  double speechVolume;
  double musicVolume;
  List<String> jokes;
  List<String> songRequestWords;
  List<String> facts;
  List<String> factIntros;
  List<String> touchReactions;
  List<String> timerStartReplies;
  List<String> timerEndPhrases;
  List<String> unknownLogIgnore;

  /// Mikrofon eşiğini ortam gürültüsüne göre kendiliğinden ayarla.
  bool micAdaptive;

  /// Konuşma bitti sayılması için gereken sessizlik (milisaniye).
  int silenceMs;

  /// Tek seferde en uzun dinleme (saniye).
  int maxListenSec;

  /// Cihazın gürültü azaltmasını kullan (bazı tabletlerde sesi bozar).
  bool noiseSuppress;

  /// Konuşma sesinin perdesi (1.0 = modelin kendi sesi, büyüdükçe daha ince ve sevimli).
  double voicePitch;

  /// Konuşma duyulup anlaşılamadığında söylenenler.
  List<String> askRepeatPhrases;

  /// Konuşma başladıktan sonra en uzun dinleme (saniye).
  int maxUtteranceSec;

  /// "Bunu mu demek istedin?" cümleleri; {soru} yerine benzeyen soru gelir.
  List<String> didYouMeanPhrases;

  /// "Hayır" denince söylenenler.
  List<String> didYouMeanNoReplies;

  /// Ses tanımanın adı yanlış yazdığı hâller (ör. "biz can", "tezcan").
  /// Yalnızca cümlenin başında aranır.
  List<String> wakeAliases;

  /// Ses tanımanın sık yanlış yazdığı sözler: her satır "yanlış = doğru" (ör. "marhaba = merhaba").
  /// Uygulamanın kendi listesine ek olarak tüm sorularda kullanılır.
  List<String> heardFixes;

  /// Ad duyulmayınca ekranda gösterilecek uyarılar; {ad} robotun adıdır.
  List<String> wakeHints;

  /// Uyarı ekranda yazılmakla kalmasın, sesli de söylensin.
  bool wakeHintSpoken;

  /// "Neler yapabilirsin?" cevabının girişleri; {liste} açık özelliklerle dolar.
  List<String> capabilityIntros;

  /// Bilmediği bir şey sorulunca öneriden önce söylenenler ("Hmm, bunu bilmiyorum.").
  List<String> unknownIntros;

  /// Bilmediği bir şey sorulunca rastgele önerdiği etkinlikler. Her satır "tür: cümle".
  /// Türler: şaka, bilmece, yarışma, tahmin, bilgi, şarkı, matematik. Yalnızca açık
  /// özellikler önerilir; "evet" denirse başlar.
  List<String> topicOffers;

  ConversationSettings({
    List<String>? greetings,
    List<String>? fallbacks,
    List<String>? idlePhrases,
    this.idleIntervalMin = 10,
    List<String>? wakeWords,
    List<String>? wakeReplies,
    this.sessionSeconds = 20,
    this.matchThreshold = 0.72,
    this.micThresholdDb = -30,
    this.speechVolume = 1.0,
    this.musicVolume = 0.8,
    List<String>? jokes,
    List<String>? songRequestWords,
    List<String>? facts,
    List<String>? factIntros,
    List<String>? touchReactions,
    List<String>? timerStartReplies,
    List<String>? timerEndPhrases,
    List<String>? unknownLogIgnore,
    this.micAdaptive = true,
    this.silenceMs = 1500,
    this.maxListenSec = 20,
    this.noiseSuppress = false,
    this.voicePitch = 1.0,
    List<String>? askRepeatPhrases,
    this.maxUtteranceSec = 12,
    List<String>? didYouMeanPhrases,
    List<String>? didYouMeanNoReplies,
    List<String>? wakeAliases,
    List<String>? heardFixes,
    List<String>? wakeHints,
    this.wakeHintSpoken = false,
    List<String>? capabilityIntros,
    List<String>? unknownIntros,
    List<String>? topicOffers,
  })  : wakeAliases = wakeAliases ?? [],
        heardFixes = heardFixes ?? [],
        wakeHints = wakeHints ?? ['Benimle konuşmak için önce adımı söyle: {ad}'],
        capabilityIntros = capabilityIntros ??
            ['Seninle neler yapabiliriz biliyor musun? {liste}. Hangisini istersin?',
             'Birlikte {liste}. Hadi birini seç!'],
        unknownIntros = unknownIntros ?? [...defaultUnknownIntros],
        topicOffers = topicOffers ?? [...defaultTopicOffers],
        didYouMeanPhrases = didYouMeanPhrases ?? ['Bunu mu demek istedin: {soru}?'],
        didYouMeanNoReplies = didYouMeanNoReplies ?? ['Tamam, bir daha başka sözlerle söyler misin?'],
        askRepeatPhrases = askRepeatPhrases ??
            ['Seni tam duyamadım, bir daha söyler misin?', 'Bir daha söyler misin? Bu sefer biraz daha yüksek sesle.'],
        facts = facts ?? [],
        factIntros = factIntros ?? [],
        touchReactions = touchReactions ?? [],
        timerStartReplies = timerStartReplies ?? [],
        timerEndPhrases = timerEndPhrases ?? [],
        unknownLogIgnore = unknownLogIgnore ?? [],
        greetings = greetings ?? [],
        fallbacks = fallbacks ?? [],
        idlePhrases = idlePhrases ?? [],
        wakeWords = wakeWords ?? [],
        wakeReplies = wakeReplies ?? [],
        jokes = jokes ?? [],
        songRequestWords = songRequestWords ?? [];

  Map<String, dynamic> toJson() => {
        'greetings': greetings,
        'fallbacks': fallbacks,
        'idlePhrases': idlePhrases,
        'idleIntervalMin': idleIntervalMin,
        'wakeWords': wakeWords,
        'wakeReplies': wakeReplies,
        'sessionSeconds': sessionSeconds,
        'matchThreshold': matchThreshold,
        'micThresholdDb': micThresholdDb,
        'speechVolume': speechVolume,
        'musicVolume': musicVolume,
        'jokes': jokes,
        'songRequestWords': songRequestWords,
        'facts': facts,
        'factIntros': factIntros,
        'touchReactions': touchReactions,
        'timerStartReplies': timerStartReplies,
        'timerEndPhrases': timerEndPhrases,
        'unknownLogIgnore': unknownLogIgnore,
        'micAdaptive': micAdaptive,
        'silenceMs': silenceMs,
        'maxListenSec': maxListenSec,
        'noiseSuppress': noiseSuppress,
        'voicePitch': voicePitch,
        'askRepeatPhrases': askRepeatPhrases,
        'maxUtteranceSec': maxUtteranceSec,
        'didYouMeanPhrases': didYouMeanPhrases,
        'didYouMeanNoReplies': didYouMeanNoReplies,
        'wakeAliases': wakeAliases,
        'heardFixes': heardFixes,
        'wakeHints': wakeHints,
        'wakeHintSpoken': wakeHintSpoken,
        'capabilityIntros': capabilityIntros,
        'unknownIntros': unknownIntros,
        'topicOffers': topicOffers,
      };

  static const defaultUnknownIntros = [
    'Hmm, bunu bilmiyorum.',
    'Onu henüz öğrenmedim.',
    'Bunu bilmiyorum ama aklıma güzel bir fikir geldi!',
    'Ah, onu bilemedim.',
    'Bunu sonra öğrenirim.',
  ];

  static const defaultTopicOffers = [
    'şaka: Sana komik bir şaka anlatayım mı?',
    'şaka: Seni biraz güldüreyim mi? Bir şakam var!',
    'bilmece: Sana bir bilmece sorayım mı?',
    'bilmece: Bilmeceleri sever misin? Bir tane sorayım mı?',
    'yarışma: Küçük bir bilgi yarışması yapalım mı?',
    'tahmin: Aklımdan bir sayı tuttum, tahmin etmek ister misin?',
    'bilgi: Sana ilginç bir bilgi söyleyeyim mi?',
    'bilgi: Çok şaşırtıcı bir şey biliyorum, anlatayım mı?',
    'şarkı: Sana bir şarkı söyleyeyim mi?',
    'matematik: Bir matematik sorusu sorayım mı? Bakalım bilecek misin!',
  ];

  factory ConversationSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return ConversationSettings();
    return ConversationSettings(
      greetings: _strList(j['greetings']),
      fallbacks: _strList(j['fallbacks']),
      idlePhrases: _strList(j['idlePhrases']),
      idleIntervalMin: _i(j['idleIntervalMin'], 10).clamp(1, 240),
      wakeWords: _strList(j['wakeWords']),
      wakeReplies: _strList(j['wakeReplies']),
      sessionSeconds: _i(j['sessionSeconds'], 20).clamp(5, 300),
      matchThreshold: _d(j['matchThreshold'], 0.72).clamp(0.4, 0.98),
      micThresholdDb: _d(j['micThresholdDb'], -30).clamp(-50.0, -10.0),
      speechVolume: _d(j['speechVolume'], 1.0).clamp(0.0, 1.0),
      musicVolume: _d(j['musicVolume'], 0.8).clamp(0.0, 1.0),
      jokes: _strList(j['jokes']),
      songRequestWords: _strList(j['songRequestWords']),
      facts: _strList(j['facts']),
      factIntros: _strList(j['factIntros']),
      touchReactions: _strList(j['touchReactions']),
      timerStartReplies: _strList(j['timerStartReplies']),
      timerEndPhrases: _strList(j['timerEndPhrases']),
      unknownLogIgnore: _strList(j['unknownLogIgnore']),
      micAdaptive: _b(j['micAdaptive'], true),
      silenceMs: _i(j['silenceMs'], 1500).clamp(600, 4000),
      maxListenSec: _i(j['maxListenSec'], 20).clamp(8, 60),
      noiseSuppress: _b(j['noiseSuppress'], false),
      voicePitch: _d(j['voicePitch'], 1.0).clamp(0.8, 1.3),
      askRepeatPhrases: j['askRepeatPhrases'] is List ? _strList(j['askRepeatPhrases']) : null,
      maxUtteranceSec: _i(j['maxUtteranceSec'], 12).clamp(5, 30),
      didYouMeanPhrases: j['didYouMeanPhrases'] is List ? _strList(j['didYouMeanPhrases']) : null,
      didYouMeanNoReplies: j['didYouMeanNoReplies'] is List ? _strList(j['didYouMeanNoReplies']) : null,
      wakeAliases: _strList(j['wakeAliases']),
      heardFixes: _strList(j['heardFixes']),
      wakeHints: j['wakeHints'] is List ? _strList(j['wakeHints']) : null,
      wakeHintSpoken: _b(j['wakeHintSpoken'], false),
      capabilityIntros: j['capabilityIntros'] is List ? _strList(j['capabilityIntros']) : null,
      unknownIntros: j['unknownIntros'] is List ? _strList(j['unknownIntros']) : null,
      topicOffers: j['topicOffers'] is List ? _strList(j['topicOffers']) : null,
    );
  }
}

/// Tablet / kiosk ayarları.
class KioskSettings {
  bool keepScreenOn;
  bool immersive;
  String orientation; // landscape, portrait, auto
  String workStart;
  String workEnd;
  List<int> workDays;
  int adminHoldSeconds;
  bool showTopBar; // masaüstünde eski üst çubuğu göster
  bool dimWhenSleeping; // uykuda ekranı karart
  bool lockOnStart; // açılışta uygulamaya sabitle (Android)

  KioskSettings({
    this.keepScreenOn = true,
    this.immersive = true,
    this.orientation = 'landscape',
    this.workStart = '08:00',
    this.workEnd = '20:00',
    List<int>? workDays,
    this.adminHoldSeconds = 3,
    this.showTopBar = false,
    this.dimWhenSleeping = true,
    this.lockOnStart = false,
  }) : workDays = workDays ?? [1, 2, 3, 4, 5, 6];

  Map<String, dynamic> toJson() => {
        'keepScreenOn': keepScreenOn,
        'immersive': immersive,
        'orientation': orientation,
        'workStart': workStart,
        'workEnd': workEnd,
        'workDays': workDays,
        'adminHoldSeconds': adminHoldSeconds,
        'showTopBar': showTopBar,
        'dimWhenSleeping': dimWhenSleeping,
        'lockOnStart': lockOnStart,
      };

  factory KioskSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return KioskSettings();
    return KioskSettings(
      keepScreenOn: _b(j['keepScreenOn'], true),
      immersive: _b(j['immersive'], true),
      orientation: _s(j['orientation'], 'landscape'),
      workStart: normalizeTime(_s(j['workStart'], '08:00')),
      workEnd: normalizeTime(_s(j['workEnd'], '20:00')),
      workDays: j['workDays'] == null ? null : _intList(j['workDays']),
      adminHoldSeconds: _i(j['adminHoldSeconds'], 3).clamp(1, 15),
      showTopBar: _b(j['showTopBar'], false),
      dimWhenSleeping: _b(j['dimWhenSleeping'], true),
      lockOnStart: _b(j['lockOnStart'], false),
    );
  }
}

/// Botun bütün kişiliği: adı, yüzü, özellikleri, duyuruları, şarkıları ve soru-cevapları.
/// Tek bir dosya olarak dışa/içe aktarılır.
/// Yapay zekâ sohbet modu (bilgisayar sürümü, Ollama). Açıkken robot yalnızca bu modelle konuşur.
class AiChatSettings {
  /// Varsayılan konuşma kuralları: çocuklarla kısa, sade ve güvenli konuşma.
  static const defaultStyle =
      'Küçük çocuklarla konuşan sevimli bir okul robotusun. Her zaman Türkçe konuş. '
      'Cevapların kısa olsun: en fazla iki üç kısa cümle. Basit, anlaşılır kelimeler kullan. '
      'Nazik, neşeli ve sabırlı ol. Emoji, liste, başlık, yıldız gibi işaretler kullanma; yalnızca düz cümle kur, çünkü cevabın sesli okunacak. '
      'Korkutucu, şiddet içeren, yetişkinlere yönelik ya da çocuklara uygun olmayan konulara girme; böyle bir soru gelirse kibarca konuyu değiştir ve öğretmenine sormasını öner. '
      'Çocuklardan adres, telefon, şifre gibi kişisel bilgi isteme. Bilmediğin bir şeyi uydurma, bilmediğini söyle. '
      'Sana aşağıda verilen bilgiler dışında okul, kişiler ya da yer hakkında bir şey bildiğini söyleme.';

  static const defaultOfflineMessage =
      'Şu anda yapay zekâ beynime bağlanamıyorum. Öğretmenine haber verir misin?';

  bool enabled;
  String host; // örn. http://localhost:11434
  String model; // örn. llama3.2:3b
  String info; // modele verilen bilgiler (botun adı dışında bildiği tek şey)
  String style; // konuşma kuralları
  double temperature;
  int maxTokens;
  int historyTurns; // hatırlanan son karşılıklı konuşma sayısı
  int forgetAfterMin; // bu kadar dakika konuşulmazsa geçmiş unutulur
  int timeoutSec;
  String offlineMessage;

  AiChatSettings({
    this.enabled = false,
    this.host = 'http://localhost:11434',
    this.model = '',
    this.info = '',
    this.style = defaultStyle,
    this.temperature = 0.6,
    this.maxTokens = 160,
    this.historyTurns = 6,
    this.forgetAfterMin = 3,
    this.timeoutSec = 60,
    this.offlineMessage = defaultOfflineMessage,
  });

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'host': host,
        'model': model,
        'info': info,
        'style': style,
        'temperature': temperature,
        'maxTokens': maxTokens,
        'historyTurns': historyTurns,
        'forgetAfterMin': forgetAfterMin,
        'timeoutSec': timeoutSec,
        'offlineMessage': offlineMessage,
      };

  factory AiChatSettings.fromJson(Map<String, dynamic>? j) {
    j ??= const {};
    final host = _s(j['host'], 'http://localhost:11434').trim();
    final style = _s(j['style'], defaultStyle);
    final off = _s(j['offlineMessage'], defaultOfflineMessage);
    return AiChatSettings(
      enabled: _b(j['enabled'], false),
      host: host.isEmpty ? 'http://localhost:11434' : host,
      model: _s(j['model'], '').trim(),
      info: _s(j['info'], ''),
      style: style.trim().isEmpty ? defaultStyle : style,
      temperature: _d(j['temperature'], 0.6).clamp(0.0, 1.5).toDouble(),
      maxTokens: _i(j['maxTokens'], 160).clamp(40, 1000),
      historyTurns: _i(j['historyTurns'], 6).clamp(0, 30),
      forgetAfterMin: _i(j['forgetAfterMin'], 3).clamp(1, 60),
      timeoutSec: _i(j['timeoutSec'], 60).clamp(10, 300),
      offlineMessage: off.trim().isEmpty ? defaultOfflineMessage : off,
    );
  }
}

class BotProfile {
  static const formatName = 'botders-profile';
  static const formatVersion = 1;

  String botName;
  String displayMode; // face (tam ekran robot yüzü) veya mascot (eski maskotlar)
  int subtitleSize;
  FaceConfig face;
  Map<String, bool> features;
  ConversationSettings conversation;
  List<Announcement> announcements;
  List<Song> songs;
  List<QaItem> qa;
  KioskSettings kiosk;
  int remotePort;
  List<QuizQuestion> quiz;
  GameSettings games;
  List<SpecialDay> specialDays;
  List<String> holidays; // "yyyy-MM-dd" veya "yyyy-MM-dd..yyyy-MM-dd"
  List<String> quickPhrases;
  PresenceSettings presence;
  ScheduleLinkSettings scheduleLink;
  InteractionSettings interaction;
  ScreenSettings screen;
  NoiseSettings noise;
  List<Birthday> birthdays;
  String birthdayText; // {isim}
  String birthdayTime; // boşsa yalnızca selamda; doluysa o saatte duyurur
  AiChatSettings ai;

  /// Yapay zekâ modu yalnızca bilgisayar sürümünde çalışır; main() ayarlar.
  static bool aiSupported = false;

  /// Yapay zekâ modunda da çalışmaya devam eden özellikler (dinleme ve ekran).
  static const aiKeepFeatures = {'autoListen', 'wakeWord', 'touchToTalk', 'subtitles', 'askRepeat', 'smartListening', 'clock', 'remotePanel', 'idleExpressions', 'sleepSchedule'};

  /// Yapay zekâ sohbet modu şu an etkin mi (açık, model seçili ve bilgisayar sürümü).
  bool get aiActive => aiSupported && ai.enabled && ai.model.trim().isNotEmpty;

  BotProfile({
    this.botName = 'BotDers',
    this.displayMode = 'face',
    this.subtitleSize = 26,
    FaceConfig? face,
    Map<String, bool>? features,
    ConversationSettings? conversation,
    List<Announcement>? announcements,
    List<Song>? songs,
    List<QaItem>? qa,
    KioskSettings? kiosk,
    this.remotePort = 8080,
    List<QuizQuestion>? quiz,
    GameSettings? games,
    List<SpecialDay>? specialDays,
    List<String>? holidays,
    List<String>? quickPhrases,
    PresenceSettings? presence,
    ScheduleLinkSettings? scheduleLink,
    InteractionSettings? interaction,
    ScreenSettings? screen,
    NoiseSettings? noise,
    List<Birthday>? birthdays,
    this.birthdayText = 'Bugün {isim} doğum günü! İyi ki doğdun {isim}, nice mutlu yıllara!',
    this.birthdayTime = '',
    AiChatSettings? ai,
  })  : ai = ai ?? AiChatSettings(),
        presence = presence ?? PresenceSettings(),
        interaction = interaction ?? InteractionSettings(),
        screen = screen ?? ScreenSettings(),
        noise = noise ?? NoiseSettings(),
        birthdays = birthdays ?? [],
        scheduleLink = scheduleLink ?? ScheduleLinkSettings(),
        quiz = quiz ?? [],
        games = games ?? GameSettings(),
        specialDays = specialDays ?? [],
        holidays = holidays ?? [],
        quickPhrases = quickPhrases ?? [],
        face = face ?? FaceConfig(),
        features = features ?? {for (final f in allFeatures) f.key: f.defaultValue},
        conversation = conversation ?? ConversationSettings(),
        announcements = announcements ?? [],
        songs = songs ?? [],
        qa = qa ?? [],
        kiosk = kiosk ?? KioskSettings();

  bool feature(String key) {
    if (aiActive && !aiKeepFeatures.contains(key)) return false;
    return featureSetting(key);
  }

  /// Özellik anahtarının kayıtlı değeri (yapay zekâ modundan bağımsız; ayar ekranı için).
  bool featureSetting(String key) {
    final v = features[key];
    if (v != null) return v;
    return allFeatures.firstWhere((f) => f.key == key, orElse: () => FeatureInfo(key, key, '', false)).defaultValue;
  }

  Song? songById(String? id) {
    for (final s in songs) {
      if (s.id == id) return s;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'format': formatName,
        'version': formatVersion,
        'botName': botName,
        'displayMode': displayMode,
        'subtitleSize': subtitleSize,
        'face': face.toJson(),
        'features': features,
        'conversation': conversation.toJson(),
        'announcements': announcements.map((a) => a.toJson()).toList(),
        'songs': songs.map((s) => s.toJson()).toList(),
        'qa': qa.map((q) => q.toJson()).toList(),
        'kiosk': kiosk.toJson(),
        'remotePort': remotePort,
        'quiz': quiz.map((q) => q.toJson()).toList(),
        'games': games.toJson(),
        'specialDays': specialDays.map((d) => d.toJson()).toList(),
        'holidays': holidays,
        'quickPhrases': quickPhrases,
        'presence': presence.toJson(),
        'scheduleLink': scheduleLink.toJson(),
        'interaction': interaction.toJson(),
        'screen': screen.toJson(),
        'noise': noise.toJson(),
        'birthdays': birthdays.map((b) => b.toJson()).toList(),
        'birthdayText': birthdayText,
        'birthdayTime': birthdayTime,
        'ai': ai.toJson(),
      };

  factory BotProfile.fromJson(Map<String, dynamic> j) {
    final featureMap = <String, bool>{for (final f in allFeatures) f.key: f.defaultValue};
    final rawFeatures = j['features'];
    if (rawFeatures is Map) {
      rawFeatures.forEach((k, v) {
        if (v is bool) featureMap[k.toString()] = v;
      });
    }
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) {
      final v = j[key];
      if (v is! List) return <T>[];
      return v.whereType<Map>().map((m) => f(Map<String, dynamic>.from(m))).toList();
    }

    return BotProfile(
      botName: _s(j['botName'], 'BotDers').trim().isEmpty ? 'BotDers' : _s(j['botName'], 'BotDers').trim(),
      displayMode: _s(j['displayMode'], 'face'),
      subtitleSize: _i(j['subtitleSize'], 26).clamp(12, 60),
      face: FaceConfig.fromJson(j['face'] is Map ? Map<String, dynamic>.from(j['face']) : null),
      features: featureMap,
      conversation: ConversationSettings.fromJson(
          j['conversation'] is Map ? Map<String, dynamic>.from(j['conversation']) : null),
      announcements: list('announcements', Announcement.fromJson),
      songs: list('songs', Song.fromJson),
      qa: list('qa', QaItem.fromJson),
      kiosk: KioskSettings.fromJson(j['kiosk'] is Map ? Map<String, dynamic>.from(j['kiosk']) : null),
      remotePort: _i(j['remotePort'], 8080).clamp(1024, 65535),
      quiz: list('quiz', QuizQuestion.fromJson),
      games: GameSettings.fromJson(j['games'] is Map ? Map<String, dynamic>.from(j['games']) : null),
      specialDays: list('specialDays', SpecialDay.fromJson),
      holidays: _strList(j['holidays']),
      quickPhrases: _strList(j['quickPhrases']),
      presence: PresenceSettings.fromJson(j['presence'] is Map ? Map<String, dynamic>.from(j['presence']) : null),
      scheduleLink:
          ScheduleLinkSettings.fromJson(j['scheduleLink'] is Map ? Map<String, dynamic>.from(j['scheduleLink']) : null),
      interaction:
          InteractionSettings.fromJson(j['interaction'] is Map ? Map<String, dynamic>.from(j['interaction']) : null),
      screen: ScreenSettings.fromJson(j['screen'] is Map ? Map<String, dynamic>.from(j['screen']) : null),
      noise: NoiseSettings.fromJson(j['noise'] is Map ? Map<String, dynamic>.from(j['noise']) : null),
      birthdays: list('birthdays', Birthday.fromJson),
      birthdayText: _s(j['birthdayText'], 'Bugün {isim} doğum günü! İyi ki doğdun {isim}, nice mutlu yıllara!'),
      birthdayTime: _s(j['birthdayTime'], '').trim().isEmpty ? '' : normalizeTime(_s(j['birthdayTime'], '')),
      ai: AiChatSettings.fromJson(j['ai'] is Map ? Map<String, dynamic>.from(j['ai']) : null),
    );
  }

  /// Bugün doğum günü olanlar.
  List<Birthday> birthdaysOn(DateTime day) => birthdays.where((b) => b.enabled && b.matches(day)).toList();

  /// Bugünün doğum günü mesajı (yoksa boş).
  String birthdayMessage(DateTime day) {
    if (!feature('birthdays')) return '';
    final names = birthdaysOn(day).map((b) => b.name.trim()).where((n) => n.isNotEmpty).toList();
    if (names.isEmpty) return '';
    final joined = names.length == 1
        ? names.first
        : '${names.sublist(0, names.length - 1).join(', ')} ve ${names.last}';
    return birthdayText.replaceAll('{isim}', joined);
  }

  /// Yüzde parti görünümü (özel gün veya doğum günü).
  bool partyDay(DateTime day) =>
      (feature('specialDays') && specialDaysOn(day).isNotEmpty) || birthdayMessage(day).isNotEmpty;

  /// Bugün tatil listesinde mi?
  bool isHoliday(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    for (final h in holidays) {
      final parts = h.split('..');
      final a = parseDay(parts.first);
      if (a == null) continue;
      final b = parts.length > 1 ? (parseDay(parts[1]) ?? a) : a;
      if (!d.isBefore(a) && !d.isAfter(b)) return true;
    }
    return false;
  }

  /// Bugüne denk gelen özel günler.
  List<SpecialDay> specialDaysOn(DateTime day) =>
      specialDays.where((s) => s.enabled && s.matches(day)).toList();

  BotProfile copy() => BotProfile.fromJson(toJson());
}


/// "2026-04-23" → tarih. Hatalıysa null.
DateTime? parseDay(String s) {
  final m = RegExp(r'^\s*(\d{4})-(\d{1,2})-(\d{1,2})\s*$').firstMatch(s);
  if (m == null) return null;
  return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
}

/// Bilgi yarışması sorusu veya bilmece.
class QuizQuestion {
  String id;
  String category; // Bilgi, Bilmece, ...
  String question;
  List<String> answers; // kabul edilen cevaplar
  String explanation; // doğru cevaptan sonra söylenecek ek bilgi (isteğe bağlı)
  bool enabled;

  QuizQuestion({
    String? id,
    this.category = 'Bilgi',
    this.question = '',
    List<String>? answers,
    this.explanation = '',
    this.enabled = true,
  })  : id = id ?? newId('qz'),
        answers = answers ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'question': question,
        'answers': answers,
        if (explanation.isNotEmpty) 'explanation': explanation,
        'enabled': enabled,
      };

  factory QuizQuestion.fromJson(Map<String, dynamic> j) => QuizQuestion(
        id: _s(j['id'], newId('qz')),
        category: _s(j['category'], 'Bilgi'),
        question: _s(j['question'], ''),
        answers: _strList(j['answers']),
        explanation: _s(j['explanation'], ''),
        enabled: _b(j['enabled'], true),
      );
}

/// Oyun (yarışma, bilmece, matematik) ayarları.
class GameSettings {
  int quizLength;
  bool includeMath;
  int mathMax;
  int guessMax; // sayı tahmin oyununda en büyük sayı
  List<String> mathOps; // + - x
  List<String> startWords;
  List<String> stopWords;
  List<String> passWords;
  List<String> correctReplies;
  List<String> wrongReplies;
  List<String> endPhrases; // {dogru} {toplam}

  /// Cevap gelmezse soru kaç saniye sonra bir kez tekrarlansın (0 = tekrarlama).
  int repeatAfterSec;

  /// Hiç etkileşim olmazsa oyundan kaç saniye sonra çıkılsın.
  int idleExitSec;

  /// "Soruyu tekrar et" anlamına gelen sözler.
  List<String> repeatWords;

  GameSettings({
    this.quizLength = 5,
    this.includeMath = true,
    this.mathMax = 10,
    this.guessMax = 20,
    List<String>? mathOps,
    List<String>? startWords,
    List<String>? stopWords,
    List<String>? passWords,
    List<String>? correctReplies,
    List<String>? wrongReplies,
    List<String>? endPhrases,
    this.repeatAfterSec = 20,
    this.idleExitSec = 60,
    List<String>? repeatWords,
  })  : repeatWords = repeatWords ??
            ['tekrar et', 'tekrar söyle', 'soruyu tekrarla', 'bir daha söyle', 'ne dedin', 'anlamadım', 'duyamadım', 'soru neydi'],
        mathOps = mathOps ?? ['+', '-'],
        startWords = startWords ?? ['yarışma yapalım', 'oyun oynayalım', 'bana soru sor', 'yarışalım'],
        stopWords = stopWords ?? ['yeter', 'bitir', 'oyunu bitir', 'dur', 'oynamak istemiyorum'],
        passWords = passWords ?? ['bilmiyorum', 'pas', 'söyle', 'cevabı söyle'],
        correctReplies = correctReplies ?? ['Bravo, doğru cevap!', 'Harikasın, bildin!', 'Süper, aynen öyle!'],
        wrongReplies = wrongReplies ?? ['Olmadı.', 'Bu sefer olmadı.', 'Hımm, o değil.'],
        endPhrases = endPhrases ?? ['{toplam} sorudan {dogru} tanesini bildin. Çok güzel oynadın!'];

  Map<String, dynamic> toJson() => {
        'quizLength': quizLength,
        'includeMath': includeMath,
        'mathMax': mathMax,
        'guessMax': guessMax,
        'mathOps': mathOps,
        'startWords': startWords,
        'stopWords': stopWords,
        'passWords': passWords,
        'correctReplies': correctReplies,
        'wrongReplies': wrongReplies,
        'endPhrases': endPhrases,
        'repeatAfterSec': repeatAfterSec,
        'idleExitSec': idleExitSec,
        'repeatWords': repeatWords,
      };

  factory GameSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return GameSettings();
    List<String>? opt(String k) => j[k] is List ? _strList(j[k]) : null;
    return GameSettings(
      quizLength: _i(j['quizLength'], 5).clamp(1, 20),
      includeMath: _b(j['includeMath'], true),
      mathMax: _i(j['mathMax'], 10).clamp(5, 100),
      guessMax: _i(j['guessMax'], 20).clamp(5, 1000),
      mathOps: opt('mathOps'),
      startWords: opt('startWords'),
      stopWords: opt('stopWords'),
      passWords: opt('passWords'),
      correctReplies: opt('correctReplies'),
      // Eski varsayılan "Olmadı ama çok yaklaştın." her yanlışta söyleniyordu ve
      // yanıltıcıydı; kayıtlı profillerden çıkarılır.
      wrongReplies: () {
        final w = opt('wrongReplies')?.where((e) => !e.toLowerCase().contains('çok yaklaştın')).toList();
        return (w == null || w.isEmpty) ? null : w;
      }(),
      endPhrases: opt('endPhrases'),
      repeatAfterSec: _i(j['repeatAfterSec'], 20).clamp(0, 120),
      idleExitSec: _i(j['idleExitSec'], 60).clamp(20, 600),
      repeatWords: opt('repeatWords'),
    );
  }
}

/// Özel gün: "04-23" (her yıl) veya "2026-05-19" (tek sefer).
class SpecialDay {
  String id;
  String date;
  String message;
  String time; // boşsa sadece selamlarken söyler, doluysa o saatte duyurur
  bool enabled;

  SpecialDay({String? id, this.date = '', this.message = '', this.time = '', this.enabled = true})
      : id = id ?? newId('od');

  bool matches(DateTime day) {
    final full = parseDay(date);
    if (full != null) return full.year == day.year && full.month == day.month && full.day == day.day;
    final m = RegExp(r'^\s*(\d{1,2})-(\d{1,2})\s*$').firstMatch(date);
    if (m == null) return false;
    return int.parse(m.group(1)!) == day.month && int.parse(m.group(2)!) == day.day;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'message': message,
        if (time.isNotEmpty) 'time': time,
        'enabled': enabled,
      };

  factory SpecialDay.fromJson(Map<String, dynamic> j) => SpecialDay(
        id: _s(j['id'], newId('od')),
        date: _s(j['date'], '').trim(),
        message: _s(j['message'], ''),
        time: _s(j['time'], '').trim().isEmpty ? '' : normalizeTime(_s(j['time'], '')),
        enabled: _b(j['enabled'], true),
      );
}

/// Gelen-gideni selamlama için saat aralığı: bu aralıkta biri görünürse hangi cümleler söylenir.
class PresenceWindow {
  String start;
  String end;
  String mode; // arrive (hoş geldin), depart (güle güle), generic (merhaba)

  PresenceWindow({this.start = '08:00', this.end = '12:00', this.mode = 'arrive'});

  bool contains(DateTime t) {
    final s = Announcement(time: start).minuteOfDay;
    final e = Announcement(time: end).minuteOfDay;
    final m = t.hour * 60 + t.minute;
    return s <= e ? (m >= s && m < e) : (m >= s || m < e);
  }

  Map<String, dynamic> toJson() => {'start': start, 'end': end, 'mode': mode};
  factory PresenceWindow.fromJson(Map<String, dynamic> j) => PresenceWindow(
        start: normalizeTime(_s(j['start'], '08:00')),
        end: normalizeTime(_s(j['end'], '12:00')),
        mode: const ['arrive', 'depart', 'generic'].contains(j['mode']) ? j['mode'] as String : 'generic',
      );
}

/// Gelen-gideni algılama (kamera / sensör) ayarları.
class PresenceSettings {
  int cooldownSeconds; // iki selam arasında en az bu kadar süre
  int absenceSeconds; // yüz bu kadar kaybolunca sonraki görünüş "yeni kişi" sayılır
  double minFaceSize; // yüz, görüntü genişliğinin en az bu oranı kadar olmalı (uzaktakileri yok say)
  int scanIntervalMs; // kameradan kaç milisaniyede bir kare incelensin
  bool pauseWhileTalking; // konuşurken / dinlerken selam verme
  String sensorMode; // single (tek sensör) veya direction (A→B gelen, B→A giden)
  int directionWindowMs; // iki sensörün tetiklenmesi arasındaki en uzun süre
  bool swapDirection; // A ve B ters takıldıysa
  int cameraRotation; // -1 = otomatik, 0/90/180/270 = elle (yüz bulamazsa dene)
  List<PresenceWindow> windows;
  List<String> arrivePhrases;
  List<String> departPhrases;
  List<String> genericPhrases;

  PresenceSettings({
    this.cooldownSeconds = 15,
    this.absenceSeconds = 6,
    this.minFaceSize = 0.12,
    this.scanIntervalMs = 600,
    this.pauseWhileTalking = true,
    this.sensorMode = 'single',
    this.directionWindowMs = 4000,
    this.swapDirection = false,
    this.cameraRotation = -1,
    List<PresenceWindow>? windows,
    List<String>? arrivePhrases,
    List<String>? departPhrases,
    List<String>? genericPhrases,
  })  : windows = windows ??
            [
              PresenceWindow(start: '07:00', end: '11:00', mode: 'arrive'),
              PresenceWindow(start: '15:00', end: '20:00', mode: 'depart'),
            ],
        arrivePhrases = arrivePhrases ?? ['Hoş geldin, {selam}!', 'Merhaba, hoş geldin!'],
        departPhrases = departPhrases ?? ['Güle güle, yine bekleriz!', 'Hoşça kal, kendine iyi bak!'],
        genericPhrases = genericPhrases ?? ['Merhaba!', '{selam}!'];

  /// Bu an için söylenecek cümle türü.
  String modeAt(DateTime t) {
    for (final w in windows) {
      if (w.contains(t)) return w.mode;
    }
    return 'generic';
  }

  List<String> phrasesFor(String mode) => switch (mode) {
        'arrive' => arrivePhrases,
        'depart' => departPhrases,
        _ => genericPhrases,
      };

  Map<String, dynamic> toJson() => {
        'cooldownSeconds': cooldownSeconds,
        'absenceSeconds': absenceSeconds,
        'minFaceSize': minFaceSize,
        'scanIntervalMs': scanIntervalMs,
        'pauseWhileTalking': pauseWhileTalking,
        'sensorMode': sensorMode,
        'directionWindowMs': directionWindowMs,
        'swapDirection': swapDirection,
        'cameraRotation': cameraRotation,
        'windows': windows.map((w) => w.toJson()).toList(),
        'arrivePhrases': arrivePhrases,
        'departPhrases': departPhrases,
        'genericPhrases': genericPhrases,
      };

  factory PresenceSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return PresenceSettings();
    List<String>? opt(String k) => j[k] is List ? _strList(j[k]) : null;
    return PresenceSettings(
      cooldownSeconds: _i(j['cooldownSeconds'], 15).clamp(3, 600),
      absenceSeconds: _i(j['absenceSeconds'], 6).clamp(1, 120),
      minFaceSize: _d(j['minFaceSize'], 0.12).clamp(0.03, 0.6),
      scanIntervalMs: _i(j['scanIntervalMs'], 600).clamp(200, 5000),
      pauseWhileTalking: _b(j['pauseWhileTalking'], true),
      sensorMode: j['sensorMode'] == 'direction' ? 'direction' : 'single',
      directionWindowMs: _i(j['directionWindowMs'], 4000).clamp(500, 20000),
      swapDirection: _b(j['swapDirection'], false),
      cameraRotation: const [-1, 0, 90, 180, 270].contains(_i(j['cameraRotation'], -1)) ? _i(j['cameraRotation'], -1) : -1,
      windows: j['windows'] is List
          ? (j['windows'] as List).whereType<Map>().map((m) => PresenceWindow.fromJson(Map<String, dynamic>.from(m))).toList()
          : null,
      arrivePhrases: opt('arrivePhrases'),
      departPhrases: opt('departPhrases'),
      genericPhrases: opt('genericPhrases'),
    );
  }
}

/// Ders programından otomatik anons ayarları.
class ScheduleLinkSettings {
  int minutesBefore; // dersten kaç dakika önce çağrı yapılsın (0 = tam başlangıçta)
  String lessonText; // {ders} {saat} kullanılabilir
  bool announceBreak; // ders bitince teneffüs anonsu
  String breakText;
  int repeat;
  String songId; // dolu ise çağrıdan sonra şarkı çalar
  List<String> classIds; // boşsa bütün sınıflar

  ScheduleLinkSettings({
    this.minutesBefore = 5,
    this.lessonText = 'Arkadaşlar, ders zamanı yaklaşıyor! Haydi sınıflarımıza geçelim.',
    this.announceBreak = false,
    this.breakText = 'Teneffüs zamanı! Koşmadan, dikkatli oynayalım.',
    this.repeat = 1,
    this.songId = '',
    List<String>? classIds,
  }) : classIds = classIds ?? [];

  Map<String, dynamic> toJson() => {
        'minutesBefore': minutesBefore,
        'lessonText': lessonText,
        'announceBreak': announceBreak,
        'breakText': breakText,
        'repeat': repeat,
        'songId': songId,
        'classIds': classIds,
      };

  factory ScheduleLinkSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return ScheduleLinkSettings();
    return ScheduleLinkSettings(
      minutesBefore: _i(j['minutesBefore'], 5).clamp(0, 60),
      lessonText: _s(j['lessonText'], ScheduleLinkSettings().lessonText),
      announceBreak: _b(j['announceBreak'], false),
      breakText: _s(j['breakText'], ScheduleLinkSettings().breakText),
      repeat: _i(j['repeat'], 1).clamp(1, 5),
      songId: _s(j['songId'], ''),
      classIds: _strList(j['classIds']),
    );
  }
}


/// Doğum günü listesi kaydı. [date] "AA-GG" (ör. 04-23).
class Birthday {
  String id;
  String name;
  String date;
  bool enabled;

  Birthday({String? id, this.name = '', this.date = '', this.enabled = true}) : id = id ?? newId('dg');

  bool matches(DateTime day) {
    final m = RegExp(r'^\s*(?:\d{4}-)?(\d{1,2})-(\d{1,2})\s*$').firstMatch(date);
    if (m == null) return false;
    return int.parse(m.group(1)!) == day.month && int.parse(m.group(2)!) == day.day;
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'date': date, 'enabled': enabled};
  factory Birthday.fromJson(Map<String, dynamic> j) => Birthday(
        id: j['id'] is String ? j['id'] as String : null,
        name: _s(j['name'], ''),
        date: _s(j['date'], ''),
        enabled: _b(j['enabled'], true),
      );
}

/// Dokunma ve canlılık ayarları.
class InteractionSettings {
  String tapAction; // tek dokunuş
  String doubleTapAction; // çift dokunuş (none ise tek dokunuş gecikmez)
  String longPressAction; // basılı tutma
  bool eyesFollowTouch; // dokunulan yere bakar
  bool eyesFollowFace; // kamera açıkken önündeki kişiye bakar
  bool mirrorFaceGaze; // gözler kişinin ters yönüne bakıyorsa aç
  int idleExpressionSeconds; // boşta mimik aralığı
  String touchEmotion; // dokununca bir an gösterilecek yüz ifadesi

  InteractionSettings({
    this.tapAction = 'listen',
    this.doubleTapAction = 'none',
    this.longPressAction = 'touchReaction',
    this.eyesFollowTouch = true,
    this.eyesFollowFace = true,
    this.mirrorFaceGaze = false,
    this.idleExpressionSeconds = 25,
    this.touchEmotion = 'happy',
  });

  static const Map<String, String> actionLabels = {
    'none': 'Hiçbir şey',
    'listen': 'Dinlemeye başla',
    'touchReaction': 'Dokunma tepkisi (tatlı bir cümle)',
    'greet': 'Selam ver',
    'joke': 'Şaka yap',
    'fact': 'Bilgi söyle',
    'quiz': 'Yarışma başlat',
    'riddle': 'Bilmece sor',
    'guess': 'Sayı tahmin oyunu',
    'time': 'Saati söyle',
    'song': 'Şarkı çal',
    'notice': 'Panodaki yazıları oku',
  };

  Map<String, dynamic> toJson() => {
        'tapAction': tapAction,
        'doubleTapAction': doubleTapAction,
        'longPressAction': longPressAction,
        'eyesFollowTouch': eyesFollowTouch,
        'eyesFollowFace': eyesFollowFace,
        'mirrorFaceGaze': mirrorFaceGaze,
        'idleExpressionSeconds': idleExpressionSeconds,
        'touchEmotion': touchEmotion,
      };

  factory InteractionSettings.fromJson(Map<String, dynamic>? j) {
    final d = InteractionSettings();
    if (j == null) return d;
    String act(dynamic v, String def) => v is String && actionLabels.containsKey(v) ? v : def;
    return InteractionSettings(
      tapAction: act(j['tapAction'], d.tapAction),
      doubleTapAction: act(j['doubleTapAction'], d.doubleTapAction),
      longPressAction: act(j['longPressAction'], d.longPressAction),
      eyesFollowTouch: _b(j['eyesFollowTouch'], d.eyesFollowTouch),
      eyesFollowFace: _b(j['eyesFollowFace'], d.eyesFollowFace),
      mirrorFaceGaze: _b(j['mirrorFaceGaze'], d.mirrorFaceGaze),
      idleExpressionSeconds: _i(j['idleExpressionSeconds'], d.idleExpressionSeconds).clamp(5, 600),
      touchEmotion: _s(j['touchEmotion'], d.touchEmotion),
    );
  }
}

/// Ekranda yüzün üstüne çizilen yazılar: saat, altyazı, pano.
class ScreenSettings {
  String clockPosition; // topRight, topLeft, topCenter, bottomRight, bottomLeft
  double clockSize;
  bool clockShowDate;
  String subtitlePosition; // bottom, top
  String subtitleColor; // #RRGGBB
  double subtitleBgOpacity; // 0..1
  double subtitleLingerSeconds; // konuşma bitince altyazı bu kadar daha ekranda kalır
  bool subtitleReadTime; // uzun cümlelerde altyazı en az okuma süresi kadar kalır
  List<String> notices; // ekran panosu yazıları ({saat} {gün} {tarih} kullanılabilir)
  int noticeSeconds; // her yazı kaç saniye kalsın
  double noticeSize;
  bool readNoticesAloud; // panoyu boşta konuşurken sesli de okusun

  ScreenSettings({
    this.clockPosition = 'topRight',
    this.clockSize = 30,
    this.clockShowDate = false,
    this.subtitlePosition = 'bottom',
    this.subtitleColor = '#FFFFFF',
    this.subtitleBgOpacity = 0.45,
    this.subtitleLingerSeconds = 4,
    this.subtitleReadTime = true,
    List<String>? notices,
    this.noticeSeconds = 8,
    this.noticeSize = 24,
    this.readNoticesAloud = false,
  }) : notices = notices ?? [];

  static const Map<String, String> clockPositions = {
    'topRight': 'Sağ üst',
    'topLeft': 'Sol üst',
    'topCenter': 'Üst orta',
    'bottomRight': 'Sağ alt',
    'bottomLeft': 'Sol alt',
  };

  Map<String, dynamic> toJson() => {
        'clockPosition': clockPosition,
        'clockSize': clockSize,
        'clockShowDate': clockShowDate,
        'subtitlePosition': subtitlePosition,
        'subtitleColor': subtitleColor,
        'subtitleBgOpacity': subtitleBgOpacity,
        'subtitleLingerSeconds': subtitleLingerSeconds,
        'subtitleReadTime': subtitleReadTime,
        'notices': notices,
        'noticeSeconds': noticeSeconds,
        'noticeSize': noticeSize,
        'readNoticesAloud': readNoticesAloud,
      };

  factory ScreenSettings.fromJson(Map<String, dynamic>? j) {
    final d = ScreenSettings();
    if (j == null) return d;
    return ScreenSettings(
      clockPosition: clockPositions.containsKey(j['clockPosition']) ? j['clockPosition'] as String : d.clockPosition,
      clockSize: _d(j['clockSize'], d.clockSize).clamp(14.0, 90.0),
      clockShowDate: _b(j['clockShowDate'], d.clockShowDate),
      subtitlePosition: j['subtitlePosition'] == 'top' ? 'top' : 'bottom',
      subtitleColor: _s(j['subtitleColor'], d.subtitleColor),
      subtitleBgOpacity: _d(j['subtitleBgOpacity'], d.subtitleBgOpacity).clamp(0.0, 1.0),
      subtitleLingerSeconds: _d(j['subtitleLingerSeconds'], d.subtitleLingerSeconds).clamp(0.0, 30.0),
      subtitleReadTime: _b(j['subtitleReadTime'], d.subtitleReadTime),
      notices: _strList(j['notices']),
      noticeSeconds: _i(j['noticeSeconds'], d.noticeSeconds).clamp(3, 120),
      noticeSize: _d(j['noticeSize'], d.noticeSize).clamp(12.0, 60.0),
      readNoticesAloud: _b(j['readNoticesAloud'], d.readNoticesAloud),
    );
  }
}

/// Gürültü uyarısı ayarları.
class NoiseSettings {
  double thresholdDb; // bu sesten yüksekse "gürültülü" sayılır (-50 sessiz, 0 çok yüksek)
  int seconds; // bu kadar saniye boyunca gürültülüyse uyarır
  int cooldownSeconds; // iki uyarı arası
  bool showMeter; // ekranda ses seviyesi göstergesi
  List<String> phrases;

  NoiseSettings({
    this.thresholdDb = -15,
    this.seconds = 6,
    this.cooldownSeconds = 120,
    this.showMeter = false,
    List<String>? phrases,
  }) : phrases = phrases ??
            [
              'Arkadaşlar, biraz sesimiz yükseldi. Lütfen daha sessiz konuşalım.',
              'Şşş! Kulaklarım çok hassas, biraz sessiz olabilir miyiz?',
            ];

  Map<String, dynamic> toJson() => {
        'thresholdDb': thresholdDb,
        'seconds': seconds,
        'cooldownSeconds': cooldownSeconds,
        'showMeter': showMeter,
        'phrases': phrases,
      };

  factory NoiseSettings.fromJson(Map<String, dynamic>? j) {
    final d = NoiseSettings();
    if (j == null) return d;
    return NoiseSettings(
      thresholdDb: _d(j['thresholdDb'], d.thresholdDb).clamp(-45.0, 0.0),
      seconds: _i(j['seconds'], d.seconds).clamp(2, 60),
      cooldownSeconds: _i(j['cooldownSeconds'], d.cooldownSeconds).clamp(15, 1800),
      showMeter: _b(j['showMeter'], d.showMeter),
      phrases: j['phrases'] is List ? _strList(j['phrases']) : d.phrases,
    );
  }
}
