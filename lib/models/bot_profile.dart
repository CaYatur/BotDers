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

  QaItem({
    String? id,
    this.category = 'Genel',
    List<String>? questions,
    List<String>? answers,
    this.action = 'none',
    this.actionArg = '',
    this.emotion = 'happy',
    this.enabled = true,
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
      );

  static const Map<String, String> actionLabels = {
    'none': 'Eylem yok',
    'playSong': 'Şarkı çal',
    'stopMusic': 'Müziği durdur',
    'tellTime': 'Saati söyle',
    'tellDate': 'Tarihi söyle',
    'tellDay': 'Günü söyle',
    'joke': 'Şaka listesinden şaka yap',
    'sleep': 'Uyku moduna geç',
    'wake': 'Uyan',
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
  })  : greetings = greetings ?? [],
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
      };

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
  })  : face = face ?? FaceConfig(),
        features = features ?? {for (final f in allFeatures) f.key: f.defaultValue},
        conversation = conversation ?? ConversationSettings(),
        announcements = announcements ?? [],
        songs = songs ?? [],
        qa = qa ?? [],
        kiosk = kiosk ?? KioskSettings();

  bool feature(String key) {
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
    );
  }

  BotProfile copy() => BotProfile.fromJson(toJson());
}
