import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'heard_log.dart';
import 'ollama_service.dart';
import '../models/bot_profile.dart';
import '../models/face_config.dart';
import '../models/student.dart';
import 'music_service.dart';
import 'profile_service.dart';
import 'robot_state.dart';
import 'storage_service.dart';
import 'schedule_service.dart';
import 'stats_service.dart';
import 'system_stt.dart';
import 'text_matcher.dart';
import 'voice_service.dart';

enum ChatState {
  idle,
  waitingForName,
  waitingForLastName,
  processingSchedule,
  quiz,
  guess,
}

enum PendingQueryType {
  none,
  todaySchedule,
  fullSchedule,
  weeklyOverview,
  lessonEnd,
  daySpecific,
}

/// Çocukla konuşmayı yöneten servis.
/// Sıra: (isimle uyandırma) → soru-cevap listesi → şarkı isteği → ders programı → öğrenci adı → anlamadım.
class ChatService extends ChangeNotifier {
  final StorageService _storage;
  final ScheduleService _schedule;
  final VoiceService _voice;
  final ProfileService _profiles;
  final MusicService _music;
  final RobotState _robot;

  ChatState _chatState = ChatState.idle;
  ChatState get chatState => _chatState;

  String _lastBotMessage = '';
  String get lastBotMessage => _lastBotMessage;

  /// Son duyulan cümle ve eşleşme bilgisi (yönetim panelinde "neyi duydu" görmek için).
  String lastHeard = '';
  String lastMatchInfo = '';

  String _partialFirstName = '';
  List<Student> _matchingStudents = [];

  PendingQueryType _pendingQueryType = PendingQueryType.none;
  int? _pendingDayOfWeek;

  Student? _activeStudent;
  DateTime? _lastInteractionTime;
  static const Duration _sessionTimeout = Duration(seconds: 15);
  Timer? _sessionTimer;
  bool _busy = false;

  /// Robot meşgulken (konuşurken) duyulan son cümle; iş bitince sırayla işlenir, kaybolmaz.
  String? _queuedText;
  bool _queuedFromText = false;

  /// Robotun en son sesli söylediği cümle ("tekrar et" denince yeniden söylenir).
  String _lastSpoken = '';
  String get lastSpoken => _lastSpoken;

  /// Robotun son söyledikleri ve bitiş zamanı: mikrofon robotun kendi sesini yakalarsa
  /// (tablet hoparlörü mikrofona çok yakın) bu sözler çocuğun cümlesi sanılmasın diye.
  final List<String> _recentSpoken = [];
  DateTime _lastSpeechEnd = DateTime.fromMillisecondsSinceEpoch(0);
  static const echoWindow = Duration(seconds: 15);

  /// Son "bilmiyorum" cevabının zamanı: gürültü art arda "bilmiyorum" dedirtmesin.
  DateTime _lastUnknownReplyAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// En son yapılan tekrarlanabilir şey (şaka, bilgi, bilmece, oyun): "bir tane daha" denince yeniden yapılır.
  Future<void> Function()? _lastRepeatable;
  String _lastRepeatableName = '';
  DateTime _lastRepeatableAt = DateTime.fromMillisecondsSinceEpoch(0);

  void _rememberRepeatable(String name, Future<void> Function() fn) {
    _lastRepeatable = fn;
    _lastRepeatableName = name;
    _lastRepeatableAt = DateTime.now();
  }

  /// Anlaşılamayan son cümle: kişi cümlesini yarıda kesilip tamamlarsa birleştirip yeniden denenir.
  String? _pendingFragment;
  DateTime _pendingFragmentAt = DateTime.fromMillisecondsSinceEpoch(0);

  DateTime _lastAskRepeat = DateTime.fromMillisecondsSinceEpoch(0);

  /// Son cevaplanan soru-cevap maddesi: "Nasılsın?" → "İyiyim" gibi devam cevapları için.
  String? _contextQaId;
  DateTime _contextQaAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const contextWindow = Duration(seconds: 45);

  /// Devam cevabının geçerli olduğu son madde (süresi geçtiyse null).
  String? get contextQaId =>
      _contextQaId != null && DateTime.now().difference(_contextQaAt) < contextWindow ? _contextQaId : null;

  /// Bilmediği bir şey sorulunca önerdiği etkinlik ("Bir bilmece sorayım mı?") ve zamanı.
  String? _offerKind;
  DateTime _offerAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const _offerWindow = Duration(seconds: 30);
  bool _offerReasked = false;
  String? get pendingOffer =>
      _offerKind != null && DateTime.now().difference(_offerAt) < _offerWindow ? _offerKind : null;

  /// Bu cümle için kayıt zaten yazıldı mı (ad duyulmadı gibi özel durumlar kendileri yazar).
  bool _loggedThisTurn = false;

  DateTime _lastSpokenWakeHint = DateTime.fromMillisecondsSinceEpoch(0);

  // "Bunu mu demek istedin?" diye sorulan ve cevap beklenen soru
  QaItem? _confirmItem;
  String _confirmHeard = '';
  DateTime _confirmAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const _confirmWindow = Duration(seconds: 20);

  /// Onay bekleniyor mu (test ve tanı için)?
  bool get awaitingConfirm =>
      _confirmItem != null && DateTime.now().difference(_confirmAt) < _confirmWindow;

  /// "Tekrar et" anlamına gelen sözler (oyun dışında da geçerli).
  static const List<String> repeatPhrases = [
    'tekrar et', 'tekrar eder misin', 'tekrar söyle', 'tekrar söyler misin', 'tekrarla',
    'ne dedin', 'ne dediniz', 'anlamadım', 'duyamadım', 'duymadım', 'görmedim', 'bir daha söyle',
    'bir daha söyler misin', 'soruyu tekrar et', 'kaçırdım',
  ];

  /// "Bir tane daha" anlamına gelen sözler.
  static const List<String> morePhrases = [
    'bir tane daha', 'bir daha', 'başka', 'başka bir tane', 'devam', 'devam et', 'yine', 'daha',
    'bir daha anlat', 'bir tane daha anlat', 'bir tane daha sor', 'başka anlat', 'başka sor',
  ];

  Student? get activeStudent => _activeStudent;

  ChatService(this._storage, this._schedule, this._voice, this._profiles, this._music, this._robot);

  /// İstatistik ve anlaşılmayan cümle kaydı (main.dart bağlar).
  StatsService? stats;
  final _rng = math.Random();

  BotProfile get _p => _profiles.profile;

  void init() {
    _voice.onResult = _handleVoiceResult;
    _voice.onUnclear = _handleUnclear;
    // Android tanıması birkaç olası cümle verir: ad bekleniyorsa adı geçeni, sayı
    // bekleniyorsa sayı olanı seç (en yakın eşleşme ilkesi).
    _voice.pickAlternative = (alts) {
      final wantWake =
          _p.feature('wakeWord') && !_robot.inSession && _chatState == ChatState.idle;
      return chooseSttAlternative(
        alts,
        wakeNames: wantWake ? wakeNames(_p) : null,
        wakeAliases: _p.conversation.wakeAliases,
        wantNumber: _chatState == ChatState.guess,
      );
    };
    _sessionTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _checkSessionTimeout();
      _checkQuizTimeout();
    });
  }

  /// Bir cümleyi söyler; yer tutucuları doldurur, yüz ifadesini ayarlar, bitene kadar bekler.
  Future<void> say(String text, {Emotion emotion = Emotion.happy, bool fill = true}) async {
    final filled = fill ? _profiles.fill(text) : text;
    _lastBotMessage = filled;
    _lastSpoken = filled;
    _recentSpoken.add(filled);
    if (_recentSpoken.length > 4) _recentSpoken.removeAt(0);
    _robot.setEmotion(emotion, hold: Duration(milliseconds: 2500 + filled.length * 70));
    notifyListeners();
    _lastSpeechEnd = DateTime.now().add(const Duration(minutes: 1)); // konuşurken "şimdi" say
    try {
      await _voice.speak(filled);
    } finally {
      _lastSpeechEnd = DateTime.now();
    }
  }

  /// Duyulan cümlede robotun az önce söylediği sözler varsa onları çıkarır.
  /// Tamamı robotun sesiyse boş döner. Çocuğun kısa cevabı ("bilmece", "evet") robotun
  /// sözlerinde geçse de atılmaz: yalnızca robotun cümlesinden art arda en az üç kelimelik
  /// (ya da cümlenin tamamı olan iki kelimelik) bir parça silinir.
  static String stripEcho(String heard, List<String> spoken) {
    final h = TextMatcher.tokens(TextMatcher.canonical(TextMatcher.normalize(heard)));
    if (h.isEmpty || spoken.isEmpty) return heard;
    final sp = [for (final x in spoken) TextMatcher.tokens(TextMatcher.canonical(TextMatcher.normalize(x)))];
    bool same(String a, String b) => a == b || (a.length >= 3 && b.length >= 3 && TextMatcher.ratio(a, b) >= 0.75);
    // h[i..] ile robot cümlesinin bir yerinden başlayan en uzun ortak art arda parça
    int runAt(int i) {
      var best = 0;
      for (final t in sp) {
        for (var j = 0; j < t.length; j++) {
          var k = 0;
          while (i + k < h.length && j + k < t.length && same(h[i + k], t[j + k])) {
            k++;
          }
          if (k > best) best = k;
        }
      }
      return best;
    }
    final keep = List<bool>.filled(h.length, true);
    var removed = 0;
    var i = 0;
    while (i < h.length) {
      final k = runAt(i);
      final whole = k == h.length && k >= 2;
      if (k >= 3 || whole) {
        for (var x = i; x < i + k; x++) {
          keep[x] = false;
        }
        removed += k;
        i += k;
      } else {
        i++;
      }
    }
    if (removed == 0) return heard;
    final rest = [for (var x = 0; x < h.length; x++) if (keep[x]) h[x]];
    // Robotun sesinden artakalan tek bir kısa ek ("mu", "ya") konuşma değildir.
    if (rest.length == 1 && rest.first.length <= 2) return '';
    return rest.join(' ');
  }


  Future<void> greet() async {
    if (_robot.isSleeping) return;
    // Açılışta selam ses modelleri açılınca söylensin (yoksa sessiz kalır ya da dinleme başlamaz).
    await _voice.modelsReady;
    if (_robot.isSleeping) return;
    if (!_p.feature('startupGreeting') || _p.conversation.greetings.isEmpty) {
      _lastBotMessage = '';
      notifyListeners();
      if (_voice.autoListen) _voice.resumeAutoListen();
      return;
    }
    _chatState = ChatState.idle;
    var text = _profiles.pick(_p.conversation.greetings, fallback: '{selam}! Ben {ad}.');
    final special = _todaysSpecialMessages(onlyUntimed: true);
    if (special.isNotEmpty) text = '$text ${special.join(' ')}';
    final bday = _p.birthdayTime.isEmpty ? _p.birthdayMessage(DateTime.now()) : '';
    if (bday.isNotEmpty) text = '$text $bday';
    await say(text, emotion: Emotion.happy);
  }

  List<String> _todaysSpecialMessages({bool onlyUntimed = false}) {
    if (!_p.feature('specialDays')) return const [];
    return _p
        .specialDaysOn(DateTime.now())
        .where((d) => !onlyUntimed || d.time.isEmpty)
        .map((d) => d.message.trim())
        .where((m) => m.isNotEmpty)
        .toList();
  }

  Future<void> startListening() async {
    await _voice.startListening(force: true);
  }

  /// Yazarak sorulan soru (klavye veya uzaktan panel). İsimle uyandırma gerekmez.
  Future<void> handleTextInput(String text) async {
    await _handleVoiceResult(text, fromText: true);
  }

  Future<void> _handleVoiceResult(String text, {bool fromText = false}) async {
    if (text.trim().isEmpty) {
      _voice.resumeAutoListen();
      return;
    }
    if (_busy) {
      // Eskiden bu cümle atılıyordu ve robot bir daha dinlemeye dönmüyordu ("görüldü atma").
      // Şimdi sıraya alınır ve iş bitince cevaplanır.
      _queuedText = text;
      _queuedFromText = fromText;
      return;
    }
    _busy = true;
    try {
      var next = text;
      var nextFromText = fromText;
      for (var guard = 0; guard < 3; guard++) {
        try {
          lastMatchInfo = '';
          await _process(next, fromText: nextFromText);
          if (!_loggedThisTurn) {
            HeardLog.instance.add(next, lastMatchInfo.isEmpty ? 'Cevap verildi' : lastMatchInfo);
          }
          _loggedThisTurn = false;
        } catch (e, st) {
          debugPrint('Cümle işlenirken hata: $e\n$st');
          await say('Bir şeyler karıştı, bir daha söyler misin?', emotion: Emotion.confused);
        }
        final q = _queuedText;
        if (q == null) break;
        _queuedText = null;
        next = q;
        nextFromText = _queuedFromText;
      }
    } finally {
      _busy = false;
      // Ne olursa olsun dinlemeye geri dön (konuşma sürüyorsa bitince kendisi döner).
      _voice.resumeAutoListen();
    }
  }

  /// Biri konuştu ama ses tanıma bir şey çıkaramadı: cevapsız bırakma, tekrar iste.
  Future<void> _handleUnclear() async {
    final wakeGate = _p.feature('wakeWord') && !_robot.inSession && _chatState == ChatState.idle;
    final tooSoon = DateTime.now().difference(_lastAskRepeat) < const Duration(seconds: 8);
    if (_busy || _robot.isSleeping || wakeGate || tooSoon || !_p.feature('askRepeat')) {
      HeardLog.instance.add('(anlaşılamadı)', _busy
          ? 'Ses anlaşılamadı (robot meşguldü)'
          : wakeGate
              ? 'Ses anlaşılamadı, ad beklendiği için sessiz kalındı'
              : tooSoon
                  ? 'Ses anlaşılamadı (az önce tekrar istenmişti)'
                  : 'Ses anlaşılamadı');
      _voice.resumeAutoListen();
      return;
    }
    HeardLog.instance.add('(anlaşılamadı)', 'Ses anlaşılamadı, tekrar istendi');
    _busy = true;
    _lastAskRepeat = DateTime.now();
    lastHeard = '(anlaşılamadı)';
    lastMatchInfo = 'Ses duyuldu ama anlaşılamadı';
    try {
      await say(_profiles.pick(_p.conversation.askRepeatPhrases, fallback: 'Seni tam duyamadım, bir daha söyler misin?'),
          emotion: Emotion.listening);
    } finally {
      _busy = false;
      _voice.resumeAutoListen();
    }
  }

  bool _isRepeatRequest(String input, {List<String> extra = const []}) => isRepeatRequest(input, extra: extra);
  bool _isMoreRequest(String input) => isMoreRequest(input);

  /// Soru-cevap listesinde en iyi eşleşmeyi bulur. Botun adı ("İzcan") hem cümleden hem
  /// sorulardan çıkarılarak karşılaştırılır: "İzcan bana şaka yap" ile "bana şaka yap" aynıdır.
  static QaMatch<QaItem>? findQa(BotProfile p, String input, {bool strict = false, String? contextId}) {
    String strip(String t) => _stripName(p, t);
    final threshold = strict ? (p.conversation.matchThreshold + 0.1).clamp(0.0, 0.98) : p.conversation.matchThreshold;
    final enabled = p.qa.where((q) => q.enabled);
    final stripped = strip(input);
    // Önce az önceki cevabın devamı ("Nasılsın?" → "iyiyim", "Şaka ister misin?" → "evet").
    if (contextId != null) {
      final follow = enabled.where((q) => q.afterId == contextId);
      if (follow.isNotEmpty) {
        // Bağlamda beklenen cevap belli olduğu için daha hoşgörülü: en yakın beklenen cevaba yuvarla.
        final m = bestMatch<QaItem>(stripped, follow, (q) => [for (final x in q.questions) strip(x)],
            threshold: math.max(0.5, threshold.toDouble() - 0.15));
        if (m != null) return m;
      }
    }
    // Devam cevapları yalnızca kendi bağlamında geçerlidir.
    return bestMatch<QaItem>(stripped, enabled.where((q) => q.afterId.isEmpty),
        (q) => [for (final x in q.questions) strip(x)],
        threshold: threshold.toDouble());
  }

  /// Robotun adının söylenebileceği hâller (uyandırma kelimeleri + ad).
  static List<String> wakeNames(BotProfile p) => [...p.conversation.wakeWords, p.botName];

  /// Cümleden robotun adını çıkarır; geriye anlamlı bir şey kalmıyorsa cümleyi olduğu gibi bırakır.
  static String _stripName(BotProfile p, String t) {
    final r = TextMatcher.stripWakeWord(t, wakeNames(p), aliases: p.conversation.wakeAliases);
    final out = (r == null || TextMatcher.normalize(r).length < 2) ? t : r;
    final extra = p.conversation.heardFixes;
    return extra.isEmpty ? out : TextMatcher.fixHeard(TextMatcher.normalize(out), extra: extra);
  }

  /// Soru-cevap listesinde tam eşleşmeyen ama yakın bir soru arar ("Bunu mu demek istedin?" için).
  /// Eşik, eşleşme hassasiyetinin 0,15 altı (en az 0,5).
  static QaMatch<QaItem>? findNearQa(BotProfile p, String input) {
    if (TextMatcher.tokens(TextMatcher.dropFillers(TextMatcher.normalize(input))).isEmpty) return null;
    String strip(String t) => _stripName(p, t);
    final lower = math.max(0.5, p.conversation.matchThreshold - 0.15);
    final m = bestMatch<QaItem>(strip(input),
        p.qa.where((q) => q.enabled && q.questions.isNotEmpty && q.afterId.isEmpty),
        (q) => [for (final x in q.questions) strip(x)],
        threshold: lower);
    if (m == null || m.score >= p.conversation.matchThreshold) return null;
    return m;
  }

  static const yesPhrases = [
    'evet', 'evet evet', 'he', 'hee', 'hı hı', 'aynen', 'doğru', 'evet doğru', 'evet onu', 'onu',
    'evet bunu', 'bunu', 'tabii', 'tabii ki', 'tamam', 'öyle', 'evet öyle', 'he onu', 'evet aynen', 'olur',
    'isterim', 'evet isterim', 'olsun', 'peki', 'hadi', 'tamamdır',
    // Ses tanımanın "evet / olur / tamam" için ölçülen yanlış yazımları
    'helet', 'hület', 'pelet', 'püleyt', 'sevet', 'evvet', 'evt', 'ewet',
    'uydur', 'ola', 'olur olur', 'kamat', 'tamat', 'tamamm',
  ];
  static const noPhrases = [
    'hayır', 'hayır hayır', 'yok', 'yoo', 'değil', 'hayır değil', 'onu değil', 'bunu değil', 'olmaz',
    'yanlış', 'hiç değil', 'hayır onu değil', 'başka', 'istemem', 'istemiyorum', 'hayır istemiyorum',
    // Ses tanımanın "hayır" için ölçülen yanlış yazımları
    'hayet', 'taya', 'ay ya', 'tiyet', 'hayırr', 'hayi', 'hayr',
  ];

  /// Kısa bir "evet" cevabı mı?
  static bool isYes(String input) => _shortMatch(input, yesPhrases);

  /// Kısa bir "hayır" cevabı mı?
  static bool isNo(String input) => _shortMatch(input, noPhrases);

  static bool _shortMatch(String input, List<String> phrases) {
    final n = TextMatcher.dropFillers(TextMatcher.normalize(input));
    if (n.isEmpty || TextMatcher.tokens(n).length > 4) return false;
    return bestMatch<String>(n, phrases, (w) => [w], threshold: 0.84) != null;
  }

  /// Onay beklerken gelen cevabı işler. İşlediyse true.
  Future<bool> _handleConfirm(String original) async {
    final item = _confirmItem;
    if (item == null) return false;
    final heard = _confirmHeard;
    _confirmItem = null;
    if (DateTime.now().difference(_confirmAt) >= _confirmWindow) return false;
    if (isYes(original)) {
      lastMatchInfo = 'Onaylandı: "${item.questions.first}"';
      stats?.logAnswered(item.id);
      await runQaItem(item);
      return true;
    }
    if (isNo(original)) {
      lastMatchInfo = 'Onaylanmadı';
      stats?.logUnknown(heard);
      await say(_profiles.pick(_p.conversation.didYouMeanNoReplies,
              fallback: 'Tamam, bir daha başka sözlerle söyler misin?'),
          emotion: Emotion.listening);
      return true;
    }
    // Başka bir şey söylendi: yeni bir cümle gibi işlensin.
    return false;
  }

  /// Yakın bir soru varsa "Bunu mu demek istedin?" diye sorar. Sorduysa true.
  Future<bool> _tryDidYouMean(String original) async {
    if (!_p.feature('qa') || !_p.feature('didYouMean')) return false;
    final m = findNearQa(_p, original);
    if (m == null) return false;
    final question = m.matchedPhrase.trim().replaceAll(RegExp(r'[\s.,!?;:]+$'), '');
    if (question.isEmpty) return false;
    _confirmItem = m.item;
    _confirmHeard = original;
    _confirmAt = DateTime.now();
    lastMatchInfo = 'Benzer: "$question" (%${(m.score * 100).round()}), onay soruldu';
    _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
    final phrase = _profiles.pick(_p.conversation.didYouMeanPhrases, fallback: 'Bunu mu demek istedin: {soru}?');
    await say(phrase.replaceAll('{soru}', question), emotion: Emotion.thinking);
    return true;
  }

  /// "Tekrar et", "ne dedin" gibi bir istek mi?
  static bool isRepeatRequest(String input, {List<String> extra = const []}) {
    final n = TextMatcher.normalize(input);
    if (n.isEmpty || TextMatcher.tokens(n).length > 7) return false;
    // Anahtar sözler: ses tanıma cümlenin kalanını bozsa da bunlar genelde doğru yazılır.
    const stems = [
      'tekrar', 'duymadim', 'duyamadim', 'gormedim', 'goremedim', 'anlamadim', 'anlayamadim',
      'bir daha soyle', 'bir daha sor', 'bir daha oku', 'ne dedin', 'ne dediniz', 'soru neydi', 'neydi soru',
      'kacirdim', 'yeniden sor', 'yeniden soyle',
      // Ses tanımanın "tekrar et / duymadım" için ölçülen yanlış yazımları
      'dekor et', 'dikor et', 'tekrar ver', 'take care let', 'buymadim', 'buyur madem', 'buy madem',
      'buyurun adam', 'buyurun adim', 'doymatim', 'doyum atim', 'duymadami', 'duymadan', 'duyamadim',
      'duymadik', 'duyamadik', 'anlamadik', 'gormedik',
    ];
    final padded = ' $n ';
    if (stems.any((st) => padded.contains(' $st'))) return true;
    return bestMatch<String>(input, [...repeatPhrases, ...extra], (w) => [w], threshold: 0.8) != null;
  }

  /// "Bir tane daha", "başka" gibi bir istek mi?
  static bool isMoreRequest(String input) {
    if (isRepeatRequest(input)) return false;
    final n = TextMatcher.normalize(input);
    if (n.isEmpty || TextMatcher.tokens(n).length > 5) return false;
    return bestMatch<String>(input, morePhrases, (w) => [w], threshold: 0.84) != null;
  }

  // ---- Yapay zekâ (Ollama) sohbeti ----
  final List<Map<String, String>> _aiHistory = [];
  DateTime _aiLast = DateTime.fromMillisecondsSinceEpoch(0);

  /// Yapay zekâ sohbet geçmişini siler (ayar değişince ya da "baştan başla" denince).
  void resetAiHistory() => _aiHistory.clear();

  Future<void> _handleAi(String text) async {
    final s = _p.ai;
    if (DateTime.now().difference(_aiLast) > Duration(minutes: s.forgetAfterMin)) _aiHistory.clear();
    _aiLast = DateTime.now();
    lastMatchInfo = 'Yapay zekâ: ${s.model}';
    _robot.setEmotion(Emotion.thinking, hold: Duration(seconds: s.timeoutSec));
    notifyListeners();
    stats?.event('ai');
    String reply;
    try {
      reply = await OllamaService.chat(botName: _p.botName, settings: s, history: _aiHistory, userText: text);
    } catch (e) {
      debugPrint('Ollama: $e');
      lastMatchInfo = 'Yapay zekâya ulaşılamadı: $e';
      await say(s.offlineMessage, emotion: Emotion.sad, fill: false);
      return;
    }
    if (reply.isEmpty) {
      await say('Bunu tam anlayamadım, başka türlü sorar mısın?', emotion: Emotion.confused, fill: false);
      return;
    }
    _aiHistory
      ..add({'role': 'user', 'content': text})
      ..add({'role': 'assistant', 'content': reply});
    final keep = s.historyTurns * 2;
    if (_aiHistory.length > keep) _aiHistory.removeRange(0, _aiHistory.length - keep);
    _aiLast = DateTime.now();
    await say(reply, emotion: Emotion.happy, fill: false);
  }

  Future<void> _process(String text, {required bool fromText}) async {
    String cleanedText = text.replaceAll(RegExp(r'[.,!?;:]+$'), '').trim();
    cleanedText = cleanedText.replaceAll(RegExp(r'^[.,!?;:]+'), '').trim();
    if (cleanedText.isEmpty) {
      _voice.resumeAutoListen();
      return;
    }
    lastHeard = cleanedText;
    debugPrint('Duyulan: $cleanedText');

    // Mikrofon robotun kendi sesini yakaladıysa o sözleri at; geriye bir şey kalmazsa sus.
    if (!fromText && DateTime.now().difference(_lastSpeechEnd) < echoWindow) {
      final rest = stripEcho(cleanedText, _recentSpoken);
      if (rest != cleanedText) {
        if (TextMatcher.normalize(rest).length < 2) {
          lastMatchInfo = 'Robotun kendi sesi duyuldu, cevap verilmedi';
          HeardLog.instance.add(cleanedText, lastMatchInfo);
          _loggedThisTurn = true;
          _voice.resumeAutoListen();
          return;
        }
        debugPrint('Robotun sesi ayıklandı: "$cleanedText" → "$rest"');
        cleanedText = rest;
      }
    }

    if (_robot.isSleeping) {
      _voice.resumeAutoListen();
      return;
    }

    // İsimle uyandırma: oturum açık değilse cümlede botun adı geçmeli.
    if (_p.feature('wakeWord') && !fromText && !_robot.inSession && _chatState == ChatState.idle) {
      final found = TextMatcher.findWakeWord(cleanedText, wakeNames(_p), aliases: _p.conversation.wakeAliases);
      if (found == null) {
        lastMatchInfo = 'Ad duyulmadı, cevap verilmedi';
        HeardLog.instance.add(cleanedText, 'Ad duyulmadı, cevap verilmedi', nameMissing: true);
        _loggedThisTurn = true;
        notifyListeners();
        await _showWakeHint();
        _voice.resumeAutoListen();
        return;
      }
      final rest = found.rest;
      _robot.clearHint();
      _robot.openSession(_p.conversation.sessionSeconds);
      _robot.markInteraction();
      if (rest.length < 2) {
        await say(_profiles.pick(_p.conversation.wakeReplies, fallback: 'Efendim?'), emotion: Emotion.listening);
        return;
      }
      cleanedText = rest;
    }

    _robot.markInteraction();
    if (_p.feature('wakeWord')) _robot.openSession(_p.conversation.sessionSeconds);

    // Yapay zekâ sohbet modu: diğer her şey devre dışı, yalnızca modelle konuşulur.
    if (_p.aiActive) {
      _chatState = ChatState.idle;
      await _handleAi(cleanedText);
      return;
    }
    _checkSessionTimeout();

    final normalizedInput = TextMatcher.trLower(cleanedText).trim();

    stats?.event('heard');

    switch (_chatState) {
      case ChatState.quiz:
        await _handleQuizAnswer(cleanedText);
        break;
      case ChatState.guess:
        await _handleGuess(cleanedText);
        break;
      case ChatState.idle:
      case ChatState.processingSchedule:
        if (_confirmItem != null && await _handleConfirm(cleanedText)) break;
        await _handleIdleState(normalizedInput, cleanedText);
        break;
      case ChatState.waitingForName:
        // Ad beklerken de soru-cevap çalışsın ("sen kimsin" denirse cevap versin)
        if (await _tryQa(cleanedText, strict: true)) {
          _chatState = ChatState.idle;
          return;
        }
        await _handleNameInput(normalizedInput, cleanedText);
        break;
      case ChatState.waitingForLastName:
        await _handleLastNameInput(normalizedInput, cleanedText);
        break;
    }
  }

  /// Ad duyulmayınca: ekranda "önce adımı söyle" yazar (ayarlıysa arada bir sesli de söyler).
  Future<void> _showWakeHint() async {
    if (!_p.feature('wakeHint')) return;
    final text = _profiles.fill(
        _profiles.pick(_p.conversation.wakeHints, key: 'wakeHints', fallback: 'Benimle konuşmak için önce adımı söyle: {ad}'));
    _robot.showHint(text, duration: const Duration(seconds: 7));
    if (_p.conversation.wakeHintSpoken &&
        DateTime.now().difference(_lastSpokenWakeHint) > const Duration(seconds: 45)) {
      _lastSpokenWakeHint = DateTime.now();
      await say(text, emotion: Emotion.listening, fill: false);
    }
  }

  void _checkSessionTimeout() {
    if (_activeStudent != null && _lastInteractionTime != null) {
      if (DateTime.now().difference(_lastInteractionTime!) > _sessionTimeout) {
        debugPrint('Session timeout - clearing active student: ${_activeStudent!.fullName}');
        _activeStudent = null;
        _lastInteractionTime = null;
        _chatState = ChatState.idle;
        notifyListeners();
      }
    }
  }

  void _updateSessionTime() {
    _lastInteractionTime = DateTime.now();
  }

  // ---------- Neler yapabilirim ----------

  /// Açık özelliklere göre robotun yapabildikleri (kısa, çocuğun söyleyebileceği hâlleriyle).
  List<String> capabilityItems() {
    final items = <String>[];
    final qa = _p.feature('qa');
    if (qa && _p.conversation.jokes.isNotEmpty) items.add('şaka yapabilirim');
    if (_p.feature('quiz')) {
      items.add('bilmece sorabilirim');
      items.add('bilgi yarışması yapabiliriz');
    }
    if (_p.feature('guessGame')) items.add('sayı tahmin oyunu oynayabiliriz');
    if (_p.feature('music') && _p.songs.any(_profiles.songAvailable)) items.add('şarkı söyleyebilirim');
    if (_p.feature('facts') && _p.conversation.facts.isNotEmpty) items.add('ilginç bilgiler anlatabilirim');
    if (_p.feature('quiz') && _p.games.includeMath) items.add('matematik sorusu sorabilirim');
    if (_p.feature('timer')) items.add('sayaç kurabilirim');
    if (qa) items.add('saati ve günü söyleyebilirim');
    if (_p.feature('scheduleQueries')) items.add('ders programını söyleyebilirim');
    return items;
  }

  /// "a, b ve c" biçiminde; en fazla [max] tane (karışık sırayla, oyunlar önde kalır).
  String capabilityList({int max = 4}) {
    final all = capabilityItems();
    if (all.isEmpty) return 'seninle sohbet edebilirim';
    final head = all.take(2).toList();
    final tail = all.skip(2).toList()..shuffle(_rng);
    final chosen = [...head, ...tail].take(max).toList()..shuffle(_rng);
    if (chosen.length == 1) return chosen.first;
    return '${chosen.sublist(0, chosen.length - 1).join(', ')} ve ${chosen.last}';
  }

  /// "Neler yapabilirsin?", "ne işe yararsın", "seninle ne yapabiliriz" gibi sorular
  /// soru-cevap listesinde yoksa da yapabildiklerini açık özelliklerden sayar.
  static bool isCapabilitiesQuestion(String input) {
    final n = ' ${TextMatcher.normalize(input)} ';
    return RegExp(r' (ne|neler) (yapabil|yaparsin|yapalim|biliyorsun|biliyon)').hasMatch(n) ||
        RegExp(r' ne ise yar').hasMatch(n) ||
        RegExp(r' (seninle|beraber|birlikte) ne (yap|oyna)').hasMatch(n) ||
        RegExp(r' neler var ').hasMatch(n);
  }

  Future<bool> _tryCapabilitiesQuestion(String original) async {
    if (!isCapabilitiesQuestion(original)) return false;
    if (capabilityItems().isEmpty) return false;
    lastMatchInfo = 'Neler yapabilirim';
    _menuKinds = availableOfferKinds();
    _menuAt = DateTime.now();
    _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
    await say(capabilitiesText(), emotion: Emotion.happy);
    return true;
  }

  /// "Neler yapabilirsin?" cevabı.
  String capabilitiesText({String? intro}) {
    final template = (intro != null && intro.contains('{liste}'))
        ? intro
        : _profiles.pick(_p.conversation.capabilityIntros,
            key: 'capabilityIntros', fallback: 'Neler mi yapabilirim? {liste}. Hangisini istersin?');
    return fillList(template, capabilityList());
  }

  /// {liste} yer tutucusunu doldurur; cümle başına gelirse ilk harfi büyütür.
  static String fillList(String template, String list) {
    final i = template.indexOf('{liste}');
    if (i < 0) return template;
    final before = template.substring(0, i).trimRight();
    final atStart = before.isEmpty || RegExp(r'[.!?:]$').hasMatch(before);
    final l = atStart && list.isNotEmpty ? TextMatcher.trUpperFirst(list) : list;
    return template.replaceAll('{liste}', l);
  }

  // ---------- Bilmediğinde konu önerme ----------

  static const offerKinds = ['şaka', 'bilmece', 'yarışma', 'tahmin', 'bilgi', 'şarkı', 'matematik'];

  /// Şu an önerilebilecek etkinlik türleri (açık özelliklere göre).
  Set<String> availableOfferKinds() {
    final k = <String>{};
    if (_p.feature('qa') && _p.conversation.jokes.isNotEmpty) k.add('şaka');
    if (_p.feature('quiz')) {
      if (_p.quiz.any((q) => q.enabled && TextMatcher.normalize(q.category) == 'bilmece')) k.add('bilmece');
      if (_p.quiz.any((q) => q.enabled) || _p.games.includeMath) k.add('yarışma');
      if (_p.games.includeMath) k.add('matematik');
    }
    if (_p.feature('guessGame')) k.add('tahmin');
    if (_p.feature('facts') && _p.conversation.facts.isNotEmpty) k.add('bilgi');
    if (_p.feature('music') && _p.songs.any(_profiles.songAvailable)) k.add('şarkı');
    return k;
  }

  /// "tür: cümle" satırını ayırır; tür tanınmıyorsa null.
  static (String, String)? parseOffer(String line) {
    final i = line.indexOf(':');
    if (i <= 0) return null;
    final kind = TextMatcher.trLower(line.substring(0, i).trim());
    final text = line.substring(i + 1).trim();
    if (text.isEmpty) return null;
    for (final k in offerKinds) {
      if (TextMatcher.normalize(kind) == TextMatcher.normalize(k)) return (k, text);
    }
    return null;
  }

  /// Rastgele, açık bir etkinliği önerir (son önerileni tekrar etmez). Önerdiyse true.
  Future<bool> _offerTopic() async {
    final avail = availableOfferKinds();
    final offers = <(String, String)>[];
    for (final l in _p.conversation.topicOffers) {
      final o = parseOffer(l);
      if (o != null && avail.contains(o.$1)) offers.add(o);
    }
    if (offers.isEmpty) return false;
    // Önce türü seç (aynı tür üst üste gelmesin), sonra o türün cümlesini.
    final kinds = offers.map((o) => o.$1).toSet().toList();
    final kind = _profiles.pick(kinds, key: 'offerKind');
    final line = _profiles.pick([for (final o in offers) if (o.$1 == kind) o.$2], key: 'offer:$kind');
    final intro = _profiles.pick(_p.conversation.unknownIntros, key: 'unknownIntros');
    _offerKind = kind;
    _offerAt = DateTime.now();
    _offerReasked = false;
    lastMatchInfo = 'Eşleşme yok, $kind önerildi';
    _lastUnknownReplyAt = DateTime.now();
    _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
    await say(intro.isEmpty ? line : '$intro $line', emotion: Emotion.thinking);
    // Süre konuşma bittikten sonra başlasın; cevap için oturum da açık kalsın.
    _offerAt = DateTime.now();
    _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
    return true;
  }

  // ---------- "Hangi oyunları oynayabilirsin?" gibi sorular ----------

  /// Az önce sayılan seçenekler ("Bilmece mi, sayı tahmini mi?"); çocuk birinin adını söylerse başlar.
  Set<String> _menuKinds = {};
  DateTime _menuAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Her etkinlik türünün cümlede aranacak kökleri (normalize edilmiş).
  static const Map<String, List<String>> kindStems = {
    'şaka': ['saka', 'fikra', 'komik'],
    'bilmece': ['bilmece'],
    'yarışma': ['yarisma', 'bilgi yarismasi'],
    'tahmin': ['tahmin', 'sayi tahmin', 'sayi oyunu'],
    'bilgi': ['bilgi', 'ilginc'],
    'şarkı': ['sarki', 'muzik', 'sarkilar'],
    'matematik': ['matematik', 'hesap', 'toplama', 'cikarma'],
  };

  static const Map<String, String> kindNames = {
    'şaka': 'şaka',
    'bilmece': 'bilmece',
    'yarışma': 'bilgi yarışması',
    'tahmin': 'sayı tahmin oyunu',
    'bilgi': 'ilginç bilgiler',
    'şarkı': 'şarkı',
    'matematik': 'matematik soruları',
  };

  /// Cümlede geçen etkinlik türleri.
  static Set<String> kindsIn(String input) {
    final n = ' ${TextMatcher.normalize(input)} ';
    final out = <String>{};
    kindStems.forEach((k, stems) {
      for (final st in stems) {
        if (n.contains(' $st')) {
          out.add(k);
          break;
        }
      }
    });
    // "bilgi yarışması" yalnızca yarışmadır
    if (out.contains('yarışma') && n.contains('bilgi yarismasi')) out.remove('bilgi');
    return out;
  }

  /// Soru mu soruluyor ("hangi oyunlar", "neler biliyorsun", "ne tür şakaların var")?
  static bool isListQuestion(String input) {
    final n = ' ${TextMatcher.normalize(input)} ';
    const q = [' hangi', ' neler', ' ne tur', ' ne cesit', ' kac tane', ' ne var', ' nelerdir', ' hangileri', ' ne oyun', ' ne gibi'];
    return q.any(n.contains);
  }

  /// "Hangi oyunları oynayabilirsin?" → oyunları sayar ve hangisini istediğini sorar; başlatmaz.
  Future<bool> _tryListQuestion(String original) async {
    if (!isListQuestion(original)) return false;
    final n = ' ${TextMatcher.normalize(original)} ';
    final avail = availableOfferKinds();
    final asked = kindsIn(original);
    final aboutGames = n.contains(' oyun');
    Set<String> kinds;
    if (aboutGames) {
      kinds = avail.intersection({'bilmece', 'yarışma', 'tahmin', 'matematik'});
    } else if (asked.isNotEmpty) {
      kinds = avail.intersection(asked);
    } else {
      return false; // "neler yapabilirsin" soru-cevaptan cevaplanır
    }
    lastMatchInfo = 'Liste sorusu: ${kinds.join(', ')}';
    if (kinds.isEmpty) {
      await say(aboutGames
          ? 'Şu an oyunlarım kapalı ama seninle sohbet edebilirim!'
          : 'Onu şu an yapamıyorum ama bana "neler yapabilirsin" diye sorabilirsin!', emotion: Emotion.thinking);
      return true;
    }
    if (kinds.length == 1 && !aboutGames) {
      final k = kinds.first;
      String text;
      if (k == 'şarkı') {
        final names = _p.songs.where(_profiles.songAvailable).map((s) => s.name).take(4).toList();
        text = names.length <= 1
            ? 'Bir şarkım var${names.isEmpty ? '' : ': ${names.first}'}. Söyleyeyim mi?'
            : 'Şu şarkıları biliyorum: ${_joinTr(names)}. Hangisini söyleyeyim?';
        if (names.length > 1) {
          _menuKinds = {'şarkı'};
          _menuAt = DateTime.now();
        }
      } else {
        text = '${TextMatcher.trUpperFirst(kindNames[k]!)} çok severim, bir sürü biliyorum! Başlayalım mı?';
      }
      _offerKind = k;
      _offerAt = DateTime.now();
      _offerReasked = false;
      _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
      await say(text, emotion: Emotion.happy);
      _offerAt = DateTime.now();
      _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
      return true;
    }
    final names = [for (final k in kinds) kindNames[k]!];
    _menuKinds = kinds;
    _menuAt = DateTime.now();
    _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
    await say(
        _profiles.pick([
          'Şunları oynayabiliriz: ${_joinTr(names)}. Hangisini istersin?',
          '${TextMatcher.trUpperFirst(_joinTr(names))} var! Sen hangisini seçersin?',
        ], key: 'listGames'),
        emotion: Emotion.happy);
    return true;
  }

  static String _joinTr(List<String> items) => items.length <= 1
      ? items.join()
      : '${items.sublist(0, items.length - 1).join(', ')} ve ${items.last}';

  /// Az önce seçenek sayıldıysa ve çocuk birini söylediyse başlatır.
  Future<bool> _handleMenuChoice(String original) async {
    if (_menuKinds.isEmpty || DateTime.now().difference(_menuAt) > const Duration(seconds: 40)) return false;
    final menu = _menuKinds;
    if (menu.length == 1 && menu.first == 'şarkı') {
      // Şarkı adı söylendiyse o çalsın (şarkı isteği kendi bakar).
      _menuKinds = {};
      return false;
    }
    final chosen = kindsIn(original).intersection(menu);
    if (chosen.isEmpty) return false;
    _menuKinds = {};
    lastMatchInfo = 'Seçim: ${chosen.first}';
    await runOffer(chosen.first);
    return true;
  }

  /// Önerinin cevabı: "evet" → başlat, "hayır" → kibarca kapat. İşlediyse true.
  /// Bir öneriye "evet" demenin yolları ("hadi sor", "sor bakalım", "anlat"...).
  static const offerYesPhrases = [
    'isterim', 'olur', 'hadi', 'hadi bakalım', 'sor', 'anlat', 'söyle', 'oynayalım', 'başla',
    'hadi sor', 'sor bakalım', 'evet sor', 'tamam sor', 'sor hadi', 'hadi anlat', 'anlat bakalım',
    'evet anlat', 'hadi söyle', 'söyle bakalım', 'hadi oynayalım', 'hadi başla', 'başlayalım', 'sorabilirsin',
    'anlatabilirsin', 'evet isterim', 'çok isterim', 'tabii ki', 'olur sor', 'olur anlat', 'hadi bakalım sor',
  ];

  /// Öneriye verilen cevap "evet" mi (en yakın eşleşmeyle; "hadi sol", "adı sor" da sayılır)?
  static bool isOfferYes(String input, String kind) {
    if (isNo(input)) return false;
    if (isYes(input) || kindsIn(input).contains(kind)) return true;
    final n = TextMatcher.tokens(TextMatcher.dropFillers(TextMatcher.normalize(input)));
    if (n.isEmpty || n.length > 5) return false;
    if (n.any((t) => const {'istemiyorum', 'istemem', 'hayir', 'yok', 'sonra'}.contains(t))) return false;
    return bestMatch<String>(input, offerYesPhrases, (w) => [w], threshold: 0.74) != null;
  }

  Future<bool> _handleOfferAnswer(String original) async {
    final kind = pendingOffer;
    if (kind == null) return false;
    // Başka bir şey istendiyse ("şarkı söyle") öneriyi bırak, o istek işlensin.
    final other = kindsIn(original)..remove(kind);
    if (other.isNotEmpty) {
      _offerKind = null;
      return false;
    }
    if (isOfferYes(original, kind)) {
      _offerKind = null;
      lastMatchInfo = 'Öneri kabul edildi: $kind';
      await runOffer(kind);
      return true;
    }
    if (isNo(original) || _matchesAny(original, const ['istemiyorum', 'sonra', 'şimdi değil'])) {
      _offerKind = null;
      lastMatchInfo = 'Öneri istenmedi';
      await say(_profiles.pick(const [
        'Tamam! Başka bir şey sormak istersen buradayım.',
        'Peki, sen ne yapmak istersin?',
        'Olur, o zaman sen bana bir şey sor!',
      ], key: 'offerNo'), emotion: Emotion.happy);
      return true;
    }
    return false;
  }

  /// Önerilen etkinliği başlatır.
  Future<void> runOffer(String kind) async {
    switch (kind) {
      case 'şaka':
        _rememberRepeatable('şaka', () => runOffer('şaka'));
        await say(_profiles.pick(_p.conversation.jokes, key: 'jokes', fallback: 'Şu an aklıma şaka gelmedi!'),
            emotion: Emotion.laughing);
        return;
      case 'bilmece':
        _rememberRepeatable('bilmece', () => runOffer('bilmece'));
        await startQuiz(category: 'Bilmece', count: 1);
        return;
      case 'yarışma':
        await startQuiz();
        return;
      case 'matematik':
        await startQuiz(mathOnly: true);
        return;
      case 'tahmin':
        await startGuessGame();
        return;
      case 'bilgi':
        _rememberRepeatable('bilgi', () => runOffer('bilgi'));
        await tellFact();
        return;
      case 'şarkı':
        final song = _music.defaultSong();
        if (song != null && _profiles.songAvailable(song)) {
          _lastBotMessage = '♪ ${song.name} ♪';
          _robot.setEmotion(Emotion.music);
          notifyListeners();
          await _music.play(song);
        } else {
          await say('Şarkım henüz yüklenmedi ama sana bir şaka anlatabilirim!', emotion: Emotion.sad);
        }
        return;
    }
  }

  // ---------- Soru-cevap ----------

  /// Soru-cevap listesinde eşleşme arar; bulursa cevap verip true döner.
  Future<bool> _tryQa(String input, {bool strict = false}) async {
    if (!_p.feature('qa')) return false;
    final match = findQa(_p, input, strict: strict, contextId: contextQaId);
    if (match == null) return false;
    lastMatchInfo = '"${match.matchedPhrase}" (%${(match.score * 100).round()})';
    stats?.logAnswered(match.item.id);
    await runQaItem(match.item);
    return true;
  }

  /// Bir soru-cevap kalemini çalıştırır (cevap + eylem).
  Future<void> runQaItem(QaItem item) async {
    const repeatable = {'joke', 'fact', 'riddle', 'math', 'quiz', 'guess'};
    if (repeatable.contains(item.action)) {
      _rememberRepeatable(item.questions.isNotEmpty ? item.questions.first : item.action, () => runQaItem(item));
    }
    final emotion = emotionFromName(item.emotion, Emotion.happy);
    final picked = item.answers.isNotEmpty ? _profiles.pick(item.answers, key: 'qa:${item.id}') : '';
    String? answer = picked.isEmpty ? null : picked;
    // Bu cevabın devamı gelebilir ("Sen nasılsın?" diye sorduysa "iyiyim" beklenir).
    _contextQaId = item.id;
    _contextQaAt = DateTime.now();
    if (_p.qa.any((q) => q.enabled && q.afterId == item.id)) {
      // Çocuk cevap verirken adı yeniden söylemek zorunda kalmasın.
      _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
    }

    switch (item.action) {
      case 'capabilities':
        answer = capabilitiesText(intro: answer);
        _menuKinds = availableOfferKinds();
        _menuAt = DateTime.now();
        _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
        break;
      case 'joke':
        answer = _profiles.pick(_p.conversation.jokes, key: 'jokes', fallback: answer ?? 'Şu an aklıma şaka gelmedi!');
        break;
      case 'tellTime':
        answer ??= 'Saat {saat}.';
        break;
      case 'tellDate':
        answer ??= 'Bugün {tarih}.';
        break;
      case 'tellDay':
        answer ??= 'Bugün {gün}.';
        break;
      case 'stopMusic':
        await _music.stop();
        break;
    }

    switch (item.action) {
      case 'quiz':
        if (answer != null) await say(answer, emotion: emotion);
        await startQuiz();
        return;
      case 'riddle':
        if (answer != null) await say(answer, emotion: emotion);
        await startQuiz(category: 'Bilmece', count: 1);
        return;
      case 'math':
        if (answer != null) await say(answer, emotion: emotion);
        await startQuiz(mathOnly: true);
        return;
      case 'fact':
        await tellFact(intro: answer);
        return;
      case 'timer':
        final minutes = int.tryParse(item.actionArg.trim()) ?? TextMatcher.parseNumber(lastHeard) ?? 5;
        await startTimer(Duration(minutes: minutes), reply: answer);
        return;
      case 'cancelTimer':
        _robot.cancelTimer();
        await say(answer ?? 'Sayacı kapattım.', emotion: emotion);
        return;
      case 'specialDay':
        final msgs = _todaysSpecialMessages();
        await say(msgs.isNotEmpty ? msgs.join(' ') : (answer ?? 'Bugün özel bir gün değil ama seninle konuşmak benim için çok özel!'),
            emotion: msgs.isNotEmpty ? Emotion.love : emotion);
        return;
    }

    switch (item.action) {
      case 'guess':
        if (answer != null) await say(answer, emotion: emotion);
        await startGuessGame();
        return;
      case 'countdown':
        await say(countdownText(item.actionArg, answer), emotion: emotion);
        return;
      case 'birthday':
        final b = _p.birthdayMessage(DateTime.now());
        await say(b.isNotEmpty ? b : (answer ?? 'Bugün listemde doğum günü olan kimse yok.'),
            emotion: b.isNotEmpty ? Emotion.love : emotion);
        return;
      case 'notice':
        await readNotices(intro: answer);
        return;
    }

    if (item.action == 'playSong') {
      final song = _p.songById(item.actionArg) ?? _music.defaultSong();
      final canPlay = _p.feature('music') && song != null && _profiles.songAvailable(song);
      if (answer != null) await say(answer, emotion: canPlay ? Emotion.music : emotion);
      if (canPlay) {
        _lastBotMessage = '♪ ${song.name} ♪';
        notifyListeners();
        await _music.play(song);
      } else if (answer == null) {
        await say('Şarkım henüz yüklenmedi.', emotion: Emotion.sad);
      }
      return;
    }

    if (answer != null) {
      await say(answer, emotion: emotion);
    } else {
      _voice.resumeAutoListen();
    }

    if (item.action == 'sleep') {
      _robot.manualSleep = true;
      _voice.suspendListening();
      _waitForManualWake();
    } else if (item.action == 'wake') {
      _robot.wakeUp();
    }
  }

  void _waitForManualWake() {
    Timer.periodic(const Duration(seconds: 1), (t) {
      if (!_robot.manualSleep) {
        t.cancel();
        _voice.resumeListening();
      }
    });
  }

  /// "Şarkı söyle" gibi genel şarkı isteği.
  Future<bool> _trySongRequest(String input) async {
    if (!_p.feature('music')) return false;
    final words = _p.conversation.songRequestWords;
    final songKeywordHit = _p.songs.any((s) => s.keywords.any(
        (k) => k.trim().isNotEmpty && TextMatcher.normalize(input).contains(TextMatcher.normalize(k))));
    final match = words.isEmpty
        ? null
        : bestMatch<String>(input, words, (w) => [w], threshold: _p.conversation.matchThreshold);
    if (match == null && !songKeywordHit) return false;
    final song = _music.songForRequest(TextMatcher.trLower(input));
    if (song == null || !_profiles.songAvailable(song)) {
      await say('Şarkım henüz yüklenmedi ama istersen sana bir şaka yapabilirim!', emotion: Emotion.sad);
      return true;
    }
    lastMatchInfo = 'Şarkı isteği: ${song.name}';
    _lastBotMessage = '♪ ${song.name} ♪';
    _robot.setEmotion(Emotion.music);
    notifyListeners();
    await _music.play(song);
    return true;
  }

  Future<void> _handleIdleState(String normalized, String original) async {
    _chatState = ChatState.idle;
    // Az önce bir etkinlik önerildiyse: "evet" başlatır, "hayır" kibarca kapatır.
    if (await _handleOfferAnswer(original)) return;
    if (await _handleMenuChoice(original)) return;

    // Konuşmanın devamı: "tekrar et", "bir tane daha"
    if (_lastSpoken.isNotEmpty && _isRepeatRequest(original)) {
      lastMatchInfo = 'Tekrar istendi';
      await say(_lastSpoken, emotion: Emotion.happy);
      return;
    }
    final again = _lastRepeatable;
    if (again != null &&
        DateTime.now().difference(_lastRepeatableAt) < const Duration(minutes: 3) &&
        _isMoreRequest(original)) {
      lastMatchInfo = 'Bir tane daha: $_lastRepeatableName';
      await again();
      return;
    }

    if (await _tryAllIntents(normalized, original)) {
      _pendingFragment = null;
      _offerKind = null;
      return;
    }

    // Cümle yarıda kesilmiş olabilir: bir önceki anlaşılamayan parçayla birleştirip dene.
    final frag = _pendingFragment;
    if (frag != null && DateTime.now().difference(_pendingFragmentAt) < const Duration(seconds: 12)) {
      final combined = '$frag $original';
      _pendingFragment = null;
      if (await _tryAllIntents(TextMatcher.trLower(combined), combined)) {
        lastMatchInfo = '$lastMatchInfo (iki parça birleştirildi)';
        return;
      }
    }
    // Tam eşleşme yok ama yakın bir soru var: cevap vermeden önce sor.
    if (await _tryDidYouMean(original)) {
      _pendingFragment = null;
      return;
    }

    _pendingFragment = original;
    _pendingFragmentAt = DateTime.now();

    lastMatchInfo = 'Eşleşme yok';
    stats?.logUnknown(original);
    final shortInput = TextMatcher.tokens(TextMatcher.dropFillers(TextMatcher.normalize(original))).length <= 3;
    // Az önce bir şey önerildi ve cevap anlaşılmadı: yeni bir konuya atlamak yerine öneriyi kısaca sor.
    final offer = pendingOffer;
    if (offer != null && shortInput) {
      if (!_offerReasked) {
        _offerReasked = true;
        lastMatchInfo = 'Öneriye verilen cevap anlaşılmadı, öneri kısaca soruldu';
        await say('${TextMatcher.trUpperFirst(kindNames[offer] ?? offer)} ister misin? Evet ya da hayır diyebilirsin.',
            emotion: Emotion.listening);
        _offerAt = DateTime.now();
        _robot.openSession(math.max(_p.conversation.sessionSeconds, 20));
      } else {
        lastMatchInfo = 'Öneriye verilen cevap yine anlaşılmadı, sessiz kalındı';
      }
      return;
    }
    // Gürültü ya da yarım sözler art arda "bilmiyorum" dedirtmesin.
    if (shortInput && DateTime.now().difference(_lastUnknownReplyAt) < const Duration(seconds: 20)) {
      lastMatchInfo = 'Kısa ve anlaşılmayan söz (az önce de anlaşılmamıştı), sessiz kalındı';
      return;
    }
    if (_p.feature('fallbackReply')) {
      // Bilmediği bir şeyde "anlayamadım, tekrar söyle" demek yerine rastgele bir etkinlik önerir.
      // ("Tekrar söyler misin?" yalnızca ses gerçekten anlaşılmadığında söylenir.)
      if (await _offerTopic()) return;
      _lastUnknownReplyAt = DateTime.now();
      await say(_profiles.pick(_p.conversation.fallbacks, key: 'fallbacks',
              fallback: 'Bunu bilmiyorum ama bana "neler yapabilirsin" diye sorabilirsin!'),
          emotion: Emotion.thinking);
    } else {
      notifyListeners();
      _voice.resumeAutoListen();
    }
  }

  /// Bütün niyetleri sırayla dener; biri cevap verdiyse true.
  Future<bool> _tryAllIntents(String normalized, String original) async {
    // "Hangi oyunları oynayabilirsin?" bir sorudur: oyunu başlatma, seçenekleri say.
    if (await _tryListQuestion(original)) return true;
    if (await _tryGuessStart(original)) return true;
    if (await _tryQuizStart(original)) return true;
    if (await _tryTimerRequest(original)) return true;
    if (await _tryQa(original)) return true;
    if (await _trySongRequest(original)) return true;
    if (await _tryCapabilitiesQuestion(original)) return true;
    if (_p.feature('scheduleQueries') && await _handleScheduleQueries(normalized, original)) return true;
    return false;
  }



  /// Ders programıyla ilgili sorular ve öğrenci adları. İşlediyse true döner.
  Future<bool> _handleScheduleQueries(String normalized, String original) async {
    // "Dersler ne zaman bitiyor?"
    if (_containsLessonEndQuery(normalized)) {
      if (_activeStudent != null) {
        _updateSessionTime();
        final result = _schedule.getLastLessonEndTime(_activeStudent!.classId);
        await say('${_activeStudent!.firstName}, $result', emotion: Emotion.happy);
      } else {
        _pendingQueryType = PendingQueryType.lessonEnd;
        _chatState = ChatState.waitingForName;
        await say('Derslerinin ne zaman bittiğini söylemem için adını söyle!', emotion: Emotion.listening);
      }
      return true;
    }

    // "Pazartesi derslerim ne?"
    final dayQuery = _mentionsDayAndLessons(normalized) ? _extractDayFromQuery(normalized) : null;
    if (dayQuery != null) {
      if (_activeStudent != null) {
        _updateSessionTime();
        final result = _schedule.getScheduleForDay(_activeStudent!.classId, dayQuery);
        await say('${_activeStudent!.firstName}, $result', emotion: Emotion.happy);
      } else {
        _pendingQueryType = PendingQueryType.daySpecific;
        _pendingDayOfWeek = dayQuery;
        _chatState = ChatState.waitingForName;
        await say('O günün derslerini söylemem için adını söyle!', emotion: Emotion.listening);
      }
      return true;
    }

    if (_containsFullScheduleQuery(normalized)) {
      if (_activeStudent != null) {
        _updateSessionTime();
        final result = _schedule.getWeeklyOverview(_activeStudent!.classId);
        await say('${_activeStudent!.firstName}, işte tüm ders programın:\n$result');
      } else {
        _pendingQueryType = PendingQueryType.fullSchedule;
        _chatState = ChatState.waitingForName;
        await say('Tüm ders programını söylemem için adını söyle!', emotion: Emotion.listening);
      }
      return true;
    }

    if (_containsWeeklyQuery(normalized)) {
      if (_activeStudent != null) {
        _updateSessionTime();
        final result = _schedule.getWeeklyOverview(_activeStudent!.classId);
        await say('${_activeStudent!.firstName}, haftalık derslerin:\n$result');
      } else {
        _pendingQueryType = PendingQueryType.weeklyOverview;
        _chatState = ChatState.waitingForName;
        await say('Haftalık ders programı için adını söyle!', emotion: Emotion.listening);
      }
      return true;
    }

    if (_containsScheduleQuery(normalized)) {
      final extractedName = _extractNameFromQuery(normalized);
      if (extractedName != null) {
        await _handleNameInput(extractedName.toLowerCase(), extractedName);
      } else if (_activeStudent != null) {
        _updateSessionTime();
        await _processScheduleForStudent(_activeStudent!);
      } else {
        _chatState = ChatState.waitingForName;
        await say('Adını öğrenebilir miyim?', emotion: Emotion.listening);
      }
      return true;
    }

    // Cümlede bir öğrenci adı var mı?
    final student = _storage.findStudentByName(original);
    if (student != null) {
      await _processScheduleForStudent(student);
      return true;
    }

    final nameParts = original.trim().split(RegExp(r'\s+'));
    if (nameParts.isNotEmpty) {
      final firstNameMatches = _storage.findStudentsByFirstName(nameParts[0]);
      if (firstNameMatches.length > 1 && nameParts.length == 1) {
        _partialFirstName = nameParts[0];
        _matchingStudents = firstNameMatches;
        final names = firstNameMatches.map((s) => s.fullName).join(', ');
        _chatState = ChatState.waitingForLastName;
        await say('$_partialFirstName adında birden fazla öğrenci var: $names. Soyadın ne?',
            emotion: Emotion.thinking);
        return true;
      }
    }

    final fuzzyMatch = _fuzzyFindStudent(normalized);
    if (fuzzyMatch != null) {
      await _processScheduleForStudent(fuzzyMatch);
      return true;
    }
    return false;
  }

  Student? _fuzzyFindStudent(String input) {
    // Remove common filler words
    final cleaned = input
        .replaceAll(RegExp(r'\b(bir|bu|şu|o|benim|ne|var|yok|ders|program|evet|hayır)\b'), '')
        .trim();
    if (cleaned.isEmpty || cleaned.length < 2) return null;

    // Try each word as a potential name
    for (final word in cleaned.split(RegExp(r'\s+'))) {
      if (word.length < 2) continue;
      final matches = _storage.findStudentsByFirstName(word);
      if (matches.length == 1) return matches.first;
    }
    return null;
  }

  Future<void> _handleNameInput(String normalized, String original) async {
    // Clean up "adım", "benim adım" etc.
    String name = original;
    name = name.replaceAll(RegExp(r'benim\s+adım\s*', caseSensitive: false), '');
    name = name.replaceAll(RegExp(r'adım\s*', caseSensitive: false), '');
    name = name.replaceAll(RegExp(r'ben\s+', caseSensitive: false), '');
    // Strip punctuation
    name = name.replaceAll(RegExp(r'[.,!?;:]+'), '').trim();

    if (name.isEmpty) {
      await say('Adını anlayamadım, tekrar söyler misin?', emotion: Emotion.confused);
      return;
    }

    // Check if both first and last name provided
    final parts = name.split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      final student = _storage.findStudentByFullName(parts[0], parts.sublist(1).join(' '));
      if (student != null) {
        await _processScheduleForStudent(student);
        return;
      }
    }

    // Try first name
    final firstName = parts[0];
    final matches = _storage.findStudentsByFirstName(firstName);

    if (matches.isEmpty) {
      _chatState = ChatState.idle;
      _pendingQueryType = PendingQueryType.none;
      await say('$firstName adında bir öğrenci bulamadım.', emotion: Emotion.confused);
      return;
    }

    if (matches.length == 1) {
      await _processScheduleForStudent(matches.first);
      return;
    }

    // Multiple matches - ask for last name
    _partialFirstName = firstName;
    _matchingStudents = matches;
    final names = matches.map((s) => s.fullName).join(', ');
    _chatState = ChatState.waitingForLastName;
    await say('$firstName adında birden fazla öğrenci var: $names. Soyadını söyler misin?', emotion: Emotion.thinking);
  }

  Future<void> _handleLastNameInput(String normalized, String original) async {
    String lastName = original.trim();
    lastName = lastName.replaceAll(RegExp(r'soyadım\s*', caseSensitive: false), '');
    // Strip punctuation
    lastName = lastName.replaceAll(RegExp(r'[.,!?;:]+'), '').trim();

    if (lastName.isEmpty) {
      await say('Soyadını anlayamadım, tekrar söyler misin?', emotion: Emotion.confused);
      return;
    }

    final student = _storage.findStudentByFullName(_partialFirstName, lastName);
    if (student != null) {
      await _processScheduleForStudent(student);
    } else {
      // Try matching from the candidate list
      final normalizedLast = lastName.toLowerCase();
      Student? found;
      for (final s in _matchingStudents) {
        if (TextMatcher.normalize(s.lastName) == TextMatcher.normalize(normalizedLast)) {
          found = s;
          break;
        }
      }
      if (found != null) {
        await _processScheduleForStudent(found);
      } else {
        _chatState = ChatState.waitingForName;
        await say('$_partialFirstName $lastName adında bir öğrenci bulamadım. Baştan deneyelim, adın ne?', emotion: Emotion.confused);
      }
    }
  }

  Future<void> _processScheduleForStudent(Student student) async {
    _chatState = ChatState.processingSchedule;
    _activeStudent = student;
    _updateSessionTime();
    notifyListeners();

    // Check if there's a pending query from before the student was identified
    final pendingType = _pendingQueryType;
    final pendingDay = _pendingDayOfWeek;
    _pendingQueryType = PendingQueryType.none;
    _pendingDayOfWeek = null;

    String message;
    switch (pendingType) {
      case PendingQueryType.fullSchedule:
        final result = _schedule.getWeeklyOverview(student.classId);
        message = '${student.firstName}, işte tüm ders programın:\n$result';
        break;
      case PendingQueryType.weeklyOverview:
        final result = _schedule.getWeeklyOverview(student.classId);
        message = '${student.firstName}, haftalık derslerin:\n$result';
        break;
      case PendingQueryType.lessonEnd:
        final result = _schedule.getLastLessonEndTime(student.classId);
        message = '${student.firstName}, $result';
        break;
      case PendingQueryType.daySpecific:
        if (pendingDay != null) {
          final result = _schedule.getScheduleForDay(student.classId, pendingDay);
          message = '${student.firstName}, $result';
        } else {
          final result = _schedule.getScheduleInfoForStudent(student);
          message = '${student.firstName}, ${result.message}';
        }
        break;
      default:
        final result = _schedule.getScheduleInfoForStudent(student);
        message = '${student.firstName}, ${result.message}';
    }

    _chatState = ChatState.idle;
    await say(message, emotion: Emotion.happy);
  }

  bool _containsScheduleQuery(String text) {
    final patterns = [
      'ders programı', 'ders program', 'dersim ne', 'dersim var',
      'şimdiki ders', 'sıradaki ders', 'şuanki ders', 'şu anki ders',
      'şu an ders', 'hangi ders', 'ne dersim var', 'bugün ders',
      'dersim', 'ders ne', 'ne der', 'program', 'dersi ne', 'ne dersi',
      'bugün ne var', 'şimdi ne var', 'yarın ne var', 'şuan ne',
      'şu an ne', 'sırada ne', 'sonraki ders', 'derse',
      'bugünkü ders', 'ne dersimiz', 'hangi derse', 'ders var mı',
      'kaçta ders', 'kaçta dersim', 'ders kaçta', 'dersler ne',
      'derslerim', 'bugün ne ders', 'programım', 'programım ne',
      'ders listesi', 'ders saat', 'ders başl',
    ];
    return patterns.any((p) => text.contains(p));
  }


  String? _extractNameFromQuery(String text) {
    // Various Turkish patterns for saying names
    final namePatterns = [
      RegExp(r'ad[ıi]m\s+(\S+)', caseSensitive: false),
      RegExp(r'ben\s+(\S+)', caseSensitive: false),
      RegExp(r"(\S+)'[ıiuünün]+\s+ders", caseSensitive: false),
      RegExp(r'ismim\s+(\S+)', caseSensitive: false),
      RegExp(r'benim\s+ad[ıi]m\s+(\S+)', caseSensitive: false),
      RegExp(r'benim\s+ismim\s+(\S+)', caseSensitive: false),
      RegExp(r'bana\s+(\S+)\s+derler', caseSensitive: false),
      RegExp(r'(\S+)\s+diye\s+çağır', caseSensitive: false),
    ];

    for (final pattern in namePatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final name = match.group(1)!;
        // Filter out common non-name words
        final excluded = ['benim', 'ne', 'var', 'yok', 'bir', 'bu', 'şu', 'o', 'ders', 'program'];
        if (!excluded.contains(name.toLowerCase())) {
          return name;
        }
      }
    }
    return null;
  }

  bool _containsLessonEndQuery(String text) {
    final patterns = [
      'ne zaman bitiyor', 'ne zaman biter', 'kaçta bitiyor', 'kaçta biter',
      'dersler ne zaman', 'ders ne zaman bit', 'derslerim ne zaman bit',
      'bugün bitiş', 'ders bitiş', 'son ders kaçta', 'son ders ne zaman',
    ];
    return patterns.any((p) => text.contains(p));
  }

  bool _containsWeeklyQuery(String text) {
    final patterns = [
      'hangi günler', 'tüm hafta', 'haftalık', 'bütün günler',
      'haftanın gün', 'tüm günler', 'her gün', 'hafta boyunca',
      'derslerim hangi gün', 'hangi günlerde',
    ];
    return patterns.any((p) => text.contains(p));
  }

  bool _containsFullScheduleQuery(String text) {
    final patterns = [
      'ders programlarımı', 'programlarımı söyle', 'programımı söyle',
      'tüm derslerimi', 'bütün derslerimi', 'tüm programımı',
      'bütün programımı', 'tüm dersleri söyle', 'bütün dersleri söyle',
      'hepsini söyle', 'tüm dersler', 'bütün dersler',
      'derslerimi söyle', 'derslerimi anlat', 'derslerimi oku',
      'ders programımı söyle', 'ders programımı anlat',
      // STT-friendly variants (handles "des", "das", "dersi" misrecognition)
      'tüm program', 'bütün program', 'programlarımı',
    ];
    if (patterns.any((p) => text.contains(p))) return true;

    // Regex-based fuzzy matching for STT errors
    // Matches "tüm/bütün/şimdi + (d/any)(e/a)(s/rs/r) + program" type patterns
    final fuzzyPatterns = [
      RegExp(r'(tüm|bütün|şimdi|hep)\s+\w*\s*program', caseSensitive: false),
      RegExp(r'(d[ae][sr]?\w*)\s*program\w*\s*söyle', caseSensitive: false),
      RegExp(r'program\w*m\w*\s+söyle', caseSensitive: false),
    ];
    return fuzzyPatterns.any((r) => r.hasMatch(text));
  }


  /// Gün adını bulur. "cumartesi" içinde "cuma" geçtiği için uzun adlar önce denenir.
  int? _extractDayFromQuery(String text) {
    const dayMap = {
      'pazartesi': 1, 'cumartesi': 6, 'çarşamba': 3, 'perşembe': 4,
      'salı': 2, 'pazar': 7, 'cuma': 5,
    };
    if (text.contains('yarın')) {
      return (DateTime.now().weekday % 7) + 1;
    }
    if (RegExp(r'\bbugün').hasMatch(text)) return null;
    final words = text.split(RegExp(r'[^a-zçğıöşü]+'));
    for (final entry in dayMap.entries) {
      if (words.any((w) => w.startsWith(entry.key) &&
          !(entry.key == 'cuma' && w.startsWith('cumartesi')) &&
          !(entry.key == 'pazar' && w.startsWith('pazartesi')))) {
        return entry.value;
      }
    }
    return null;
  }

  bool _mentionsDayAndLessons(String text) {
    return _extractDayFromQuery(text) != null &&
        (text.contains('ders') || text.contains('program') || text.contains('ne var'));
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    super.dispose();
  }

  // ---------- Oyunlar: bilgi yarışması, bilmece, matematik ----------

  final List<_QuizRound> _quizRounds = [];
  int _quizIndex = 0;
  int _quizCorrect = 0;
  int _quizTries = 0;
  DateTime _quizLastActivity = DateTime.now();
  bool _questionRepeated = false;
  bool get inQuiz => _chatState == ChatState.quiz;

  Future<bool> _tryQuizStart(String input) async {
    if (!_p.feature('quiz') || _p.games.startWords.isEmpty) return false;
    final norm = TextMatcher.normalize(input);
    if (RegExp(r'\bbilmece').hasMatch(norm)) {
      _rememberRepeatable('bilmece', () => startQuiz(category: 'Bilmece', count: 1));
      await startQuiz(category: 'Bilmece', count: 1);
      return true;
    }
    if (RegExp(r'\b(matematik|toplama|cikarma|carpma)').hasMatch(norm) && RegExp(r'\b(sor|oyna|yap|yaris)').hasMatch(norm)) {
      _rememberRepeatable('matematik', () => startQuiz(mathOnly: true));
      await startQuiz(mathOnly: true);
      return true;
    }
    final m = bestMatch<String>(input, _p.games.startWords, (w) => [w], threshold: _p.conversation.matchThreshold);
    if (m == null) return false;
    lastMatchInfo = 'Oyun: "${m.matchedPhrase}"';
    await startQuiz();
    return true;
  }

  _QuizRound _mathRound() {
    final g = _p.games;
    final ops = g.mathOps.where((o) => ['+', '-', 'x'].contains(o)).toList();
    final op = ops.isEmpty ? '+' : ops[_rng.nextInt(ops.length)];
    final max = g.mathMax;
    int a, b, r;
    String word;
    switch (op) {
      case '-':
        a = 1 + _rng.nextInt(max);
        b = _rng.nextInt(a + 1);
        r = a - b;
        word = 'eksi';
        break;
      case 'x':
        final lim = math.max(2, math.min(10, max));
        a = 1 + _rng.nextInt(lim);
        b = 1 + _rng.nextInt(lim);
        r = a * b;
        word = 'çarpı';
        break;
      default:
        a = _rng.nextInt(max + 1);
        b = _rng.nextInt(max - a + 1);
        r = a + b;
        word = 'artı';
    }
    return _QuizRound('$a $word $b kaç eder?', ['$r'], '', number: r);
  }

  /// Oyunu başlatır. [category] verilirse sadece o kategoriden sorar.
  Future<void> startQuiz({String? category, int? count, bool mathOnly = false}) async {
    if (!_p.feature('quiz')) {
      await say('Şu an oyun oynayamıyorum ama sohbet edebiliriz!', emotion: Emotion.sad);
      return;
    }
    final g = _p.games;
    final total = count ?? g.quizLength;
    final pool = mathOnly
        ? <QuizQuestion>[]
        : _p.quiz
            .where((q) => q.enabled && q.question.trim().isNotEmpty && q.answers.isNotEmpty)
            .where((q) => category == null || TextMatcher.normalize(q.category) == TextMatcher.normalize(category))
            .toList()
      ..shuffle(_rng);
    _quizRounds.clear();
    for (var i = 0; i < total; i++) {
      final useMath = mathOnly || (g.includeMath && category == null && (pool.isEmpty || _rng.nextInt(3) == 0));
      if (useMath) {
        _quizRounds.add(_mathRound());
      } else if (pool.isNotEmpty) {
        final q = pool.removeLast();
        _quizRounds.add(_QuizRound(q.question, q.answers, q.explanation));
      } else {
        break;
      }
    }
    if (_quizRounds.isEmpty) {
      await say(category == 'Bilmece' ? 'Henüz bilmece öğrenmedim.' : 'Henüz soru listem boş.', emotion: Emotion.sad);
      return;
    }
    _quizIndex = 0;
    _quizCorrect = 0;
    _chatState = ChatState.quiz;
    stats?.event('quiz');
    if (_quizRounds.length > 1) {
      await say('Haydi oynayalım! ${_quizRounds.length} soru soracağım.', emotion: Emotion.laughing);
    }
    await _askCurrent();
  }

  Future<void> _askCurrent({bool repeat = false}) async {
    _clearAnswerConfirm();
    if (!repeat) _quizTries = 0;
    _questionRepeated = repeat;
    _quizLastActivity = DateTime.now();
    final r = _quizRounds[_quizIndex];
    if (_quizRounds.length > 1) _robot.gameBadge = '${_quizIndex + 1}/${_quizRounds.length} • ✓ $_quizCorrect';
    stats?.event('quizAsked');
    final prefix = repeat
        ? 'Soruyu tekrar ediyorum: '
        : (_quizRounds.length > 1 ? '${_quizIndex + 1}. soru: ' : '');
    await say('$prefix${r.question}', emotion: Emotion.thinking);
    _quizLastActivity = DateTime.now(); // süre, soru söylendikten sonra başlasın
  }

  /// Sayı ya da cevap "emin olmadan" duyulduğunda sorulan "X mi dedin?" için bekleyen değer.
  /// Evet derse bu değer cevap sayılır, hayır derse hak düşmeden yeniden istenir.
  int? _confirmNumber;
  String? _confirmAnswer;

  void _clearAnswerConfirm() {
    _confirmNumber = null;
    _confirmAnswer = null;
  }

  /// Sorunun beklediği sayı: sayı sorusu ya da cevabı sayı olan soru.
  int? _expectedNumber(_QuizRound r) {
    if (r.number != null) return r.number;
    for (final a in r.answers) {
      final n = int.tryParse(TextMatcher.normalize(a));
      if (n != null) return n;
    }
    return null;
  }

  /// Cevabı değerlendirir. Ses tanıma hatalarını hesaba katar: duyulan, beklenen cevaba
  /// çok yakınsa doğru sayılır; biraz yakınsa [ask] ile "X mi dedin?" diye sorulur.
  ({bool correct, String? ask, int? heard}) _checkAnswer(_QuizRound r, String input) {
    final expNum = _expectedNumber(r);
    if (expNum != null) {
      final loose = TextMatcher.parseNumberLoose(input);
      if (loose == null) {
        // Sayı cevabı olan ama metin cevapları da kabul eden sorular ("üç" / "3")
        if (r.number == null && _textCorrect(r, input)) return (correct: true, ask: null, heard: null);
        return (correct: false, ask: null, heard: null);
      }
      if (!loose.sure) return (correct: false, ask: '${loose.value} mi dedin?', heard: loose.value);
      return (correct: loose.value == expNum, ask: null, heard: loose.value);
    }
    if (_textCorrect(r, input)) return (correct: true, ask: null, heard: null);
    // Yakın ama emin değil: hangi cevaba benziyorsa onu sor.
    String? near;
    var best = 0.0;
    for (final a in r.answers) {
      final sc = TextMatcher.answerScore(input, a);
      if (sc > best) {
        best = sc;
        near = a;
      }
    }
    if (near != null && best >= 0.62) {
      return (correct: false, ask: '"${near.trim()}" mi dedin?', heard: null);
    }
    return (correct: false, ask: null, heard: null);
  }

  bool _textCorrect(_QuizRound r, String input) {
    final norm = TextMatcher.normalize(input);
    for (final a in r.answers) {
      final an = TextMatcher.normalize(a);
      if (an.isEmpty) continue;
      if (' $norm '.contains(' $an ')) return true;
      if (TextMatcher.answerScore(input, a) >= 0.78) return true;
    }
    return bestMatch<String>(input, r.answers, (a) => [a], threshold: 0.7) != null;
  }

  bool _matchesAny(String input, List<String> words) =>
      words.isNotEmpty && bestMatch<String>(input, words, (w) => [w], threshold: 0.8) != null;

  Future<void> _handleQuizAnswer(String input) async {
    if (_quizRounds.isEmpty) {
      _chatState = ChatState.idle;
      return;
    }
    _quizLastActivity = DateTime.now();
    final g = _p.games;
    final r = _quizRounds[_quizIndex];
    if (_matchesAny(input, g.stopWords)) {
      await _endQuiz(early: true);
      return;
    }
    // "X mi dedin?" sorusuna gelen cevap
    var check = _checkAnswer(r, input);
    if (_confirmNumber != null || _confirmAnswer != null) {
      final cn = _confirmNumber, ca = _confirmAnswer;
      _clearAnswerConfirm();
      if (isYes(input)) {
        final ok = cn != null ? cn == _expectedNumber(r) : true;
        check = (correct: ok, ask: null, heard: cn);
        lastMatchInfo = 'Oyun: onaylandı (${cn ?? ca})';
      } else if (isNo(input)) {
        lastMatchInfo = 'Oyun: yanlış duymuşum, yeniden istendi';
        await say(_profiles.pick(const ['Peki, yanlış duymuşum. Cevabın neydi?', 'Tamam, bir daha söyler misin?'],
            key: 'confirmNo'), emotion: Emotion.listening);
        return;
      }
    }
    // "Tekrar et", "soru neydi", "duymadım": soruyu yeniden sor, deneme hakkından düşme.
    if (check.heard == null && !check.correct && check.ask == null &&
        _isRepeatRequest(input, extra: g.repeatWords)) {
      await _askCurrent(repeat: true);
      return;
    }
    if (check.ask != null) {
      // Ses tanıma emin değil: cevabı tahmin etmek yerine sor, hakkından düşme.
      _confirmNumber = check.ask!.startsWith('"') ? null : check.heard;
      if (_confirmNumber == null) _confirmAnswer = check.ask;
      lastMatchInfo = 'Oyun: emin olunamadı, "${check.ask}" diye soruldu';
      await say(check.ask!, emotion: Emotion.thinking);
      return;
    }
    final echo = check.heard == null ? '' : 'Sen ${check.heard} dedin. ';
    if (check.correct) {
      _quizCorrect++;
      stats?.event('quizCorrect');
      final extra = r.explanation.isNotEmpty ? ' ${r.explanation}' : '';
      await say('${_profiles.pick(g.correctReplies, key: 'correct', fallback: 'Doğru!')}$extra', emotion: Emotion.laughing);
    } else if (_matchesAny(input, g.passWords)) {
      await say('Cevap: ${r.answers.first}.', emotion: Emotion.wink);
    } else if (_expectedNumber(r) != null && check.heard == null) {
      // Sayı sorusunda sayı duyulamadı: hakkından düşme, yeniden iste.
      lastMatchInfo = 'Oyun: sayı duyulamadı, yeniden istendi';
      await say(_profiles.pick(const ['Sayıyı tam duyamadım, bir daha söyler misin?', 'Kaç dedin? Bir daha söyler misin?'],
          key: 'quizNoNumber'), emotion: Emotion.listening);
      return;
    } else if (_quizTries == 0) {
      _quizTries++;
      await say('$echo${_profiles.pick(g.wrongReplies, key: 'wrong', fallback: 'Olmadı.')} Bir daha dene!',
          emotion: Emotion.confused);
      return;
    } else {
      await say('$echo${_profiles.pick(g.wrongReplies, key: 'wrong', fallback: 'Olmadı.')} Doğru cevap: ${r.answers.first}.',
          emotion: Emotion.sad);
    }
    _quizIndex++;
    if (_quizIndex >= _quizRounds.length) {
      await _endQuiz();
    } else {
      await _askCurrent();
    }
  }

  Future<void> _endQuiz({bool early = false}) async {
    _clearAnswerConfirm();
    final total = early ? _quizIndex : _quizRounds.length;
    _chatState = ChatState.idle;
    _robot.gameBadge = '';
    _quizRounds.clear();
    if (total <= 1 && !early) {
      _voice.resumeAutoListen();
      return; // tek bilmece: ayrıca puan söylemeye gerek yok
    }
    if (early && total == 0) {
      await say('Tamam, oyunu bitirdik. İstediğin zaman yine oynarız!', emotion: Emotion.happy);
      return;
    }
    final text = _profiles
        .pick(_p.games.endPhrases, fallback: '{toplam} sorudan {dogru} tanesini bildin!')
        .replaceAll('{dogru}', '$_quizCorrect')
        .replaceAll('{toplam}', '$total');
    final ratio = total == 0 ? 0 : _quizCorrect / total;
    await say(text, emotion: ratio >= 0.8 ? Emotion.love : Emotion.happy);
  }

  /// Oyunda cevap gelmezse: önce soruyu bir kez tekrarlar, uzun süre etkileşim olmazsa
  /// oyunu bitirdiğini söyleyerek çıkar. Süreler profilde ayarlanır.
  void _checkQuizTimeout() {
    if (!inGame) return;
    // Robot konuşurken, düşünürken ya da biri konuşurken sayma.
    if (_busy || _voice.state == VoiceState.speaking || _voice.state == VoiceState.thinking || _voice.isHearingSpeech) {
      return;
    }
    final g = _p.games;
    final idle = DateTime.now().difference(_quizLastActivity);
    if (idle >= Duration(seconds: g.idleExitSec)) {
      _runExclusive(_exitGameForInactivity);
      return;
    }
    if (g.repeatAfterSec > 0 && !_questionRepeated && idle >= Duration(seconds: g.repeatAfterSec)) {
      _questionRepeated = true;
      _runExclusive(() => _chatState == ChatState.quiz ? _askCurrent(repeat: true) : _repeatGuessPrompt());
    }
  }

  Future<void> _runExclusive(Future<void> Function() fn) async {
    if (_busy) return;
    _busy = true;
    try {
      await fn();
    } catch (e) {
      debugPrint('Oyun zamanlayıcı hatası: $e');
    } finally {
      _busy = false;
      final q = _queuedText;
      _queuedText = null;
      if (q != null) {
        await _handleVoiceResult(q, fromText: _queuedFromText);
      } else {
        _voice.resumeAutoListen();
      }
    }
  }

  Future<void> _exitGameForInactivity() async {
    _clearAnswerConfirm();
    if (!inGame) return;
    final wasGuess = _chatState == ChatState.guess;
    final target = _guessTarget;
    _chatState = ChatState.idle;
    _robot.gameBadge = '';
    _quizRounds.clear();
    _guessTarget = null;
    notifyListeners();
    await say(
        wasGuess && target != null
            ? 'Uzun süredir ses gelmedi, oyunu bitirdim. Tuttuğum sayı $target idi. İstediğin zaman yine oynarız!'
            : 'Uzun süredir cevap gelmedi, oyunu bitirdim. İstediğin zaman yine oynarız!',
        emotion: Emotion.wink);
  }

  Future<void> _repeatGuessPrompt() async {
    _questionRepeated = true;
    await say('Aklımdan 1 ile ${_p.games.guessMax} arasında bir sayı tuttum. Hangi sayı olduğunu tahmin et!',
        emotion: Emotion.wink);
    _quizLastActivity = DateTime.now();
  }

  // ---------- Sayı tahmin oyunu ----------

  int? _guessTarget;
  int _guessTries = 0;

  bool get inGame => _chatState == ChatState.quiz || _chatState == ChatState.guess;

  Future<bool> _tryGuessStart(String input) async {
    if (!_p.feature('guessGame')) return false;
    final n = TextMatcher.normalize(input);
    if (!RegExp(r'\b(sayi|rakam)').hasMatch(n) || !RegExp(r'\b(tahmin|tut|bul)').hasMatch(n)) return false;
    lastMatchInfo = 'Sayı tahmin oyunu';
    await startGuessGame();
    return true;
  }

  Future<void> startGuessGame() async {
    if (!_p.feature('guessGame')) {
      await say('Bu oyun şu an kapalı ama sohbet edebiliriz!', emotion: Emotion.sad);
      return;
    }
    final max = _p.games.guessMax;
    _guessTarget = 1 + _rng.nextInt(max);
    _guessTries = 0;
    _clearAnswerConfirm();
    _quizLastActivity = DateTime.now();
    _questionRepeated = false;
    _chatState = ChatState.guess;
    _robot.gameBadge = 'Sayı tahmini';
    stats?.event('quiz');
    await say('Aklımdan 1 ile $max arasında bir sayı tuttum. Bil bakalım hangisi?', emotion: Emotion.wink);
  }

  Future<void> _handleGuess(String input) async {
    final target = _guessTarget;
    if (target == null) {
      _chatState = ChatState.idle;
      return;
    }
    _quizLastActivity = DateTime.now();
    final g = _p.games;
    if (_matchesAny(input, g.stopWords)) {
      _endGuess();
      await say('Tamam, bitirdik. Tuttuğum sayı $target idi!', emotion: Emotion.wink);
      return;
    }
    if (_matchesAny(input, g.passWords)) {
      _endGuess();
      await say('Tuttuğum sayı $target idi. Bir dahaki sefere!', emotion: Emotion.wink);
      return;
    }
    int? n;
    if (_confirmNumber != null) {
      final cn = _confirmNumber;
      _clearAnswerConfirm();
      if (isYes(input)) {
        n = cn;
      } else if (isNo(input)) {
        lastMatchInfo = 'Sayı tahmini: yanlış duymuşum';
        await say(_profiles.pick(const ['Peki, yanlış duymuşum. Kaç dedin?', 'Tamam, sayını bir daha söyler misin?'],
            key: 'confirmNo'), emotion: Emotion.listening);
        return;
      }
    }
    if (n == null) {
      final loose = TextMatcher.parseNumberLoose(input, min: 1, max: g.guessMax);
      if (loose != null && !loose.sure) {
        // Emin değil: tahmin hakkı yemeden sor.
        _confirmNumber = loose.value;
        lastMatchInfo = 'Sayı tahmini: emin olunamadı, "${loose.value} mi?" diye soruldu';
        await say('${loose.value} mi dedin?', emotion: Emotion.thinking);
        return;
      }
      n = loose?.value;
    }
    if (n == null && _isRepeatRequest(input, extra: g.repeatWords)) {
      await _repeatGuessPrompt();
      return;
    }
    if (n == null) {
      lastMatchInfo = 'Sayı tahmini: sayı duyulamadı';
      await say('Sayıyı tam duyamadım. 1 ile ${g.guessMax} arasında bir sayı söyler misin?', emotion: Emotion.listening);
      return;
    }
    lastMatchInfo = 'Sayı tahmini: $n';
    _guessTries++;
    if (n == target) {
      _endGuess();
      stats?.event('quizCorrect');
      final how = _guessTries == 1 ? 'İlk denemede bildin, inanılmaz!' : '$_guessTries denemede bildin!';
      await say('${_profiles.pick(g.correctReplies, fallback: 'Bravo!')} Sayı $target. $how', emotion: Emotion.laughing);
      return;
    }
    if (_guessTries >= 10) {
      _endGuess();
      await say('Sen $n dedin. Hakkın bitti ama çok güzel oynadın! Tuttuğum sayı $target idi.', emotion: Emotion.wink);
      return;
    }
    final hint = n < target ? 'Daha büyük bir sayı söyle.' : 'Daha küçük bir sayı söyle.';
    final close = (n - target).abs() <= (g.guessMax / 10).ceil() ? ' Çok yaklaştın!' : '';
    await say('Sen $n dedin. $hint$close', emotion: Emotion.thinking);
  }

  void _endGuess() {
    _clearAnswerConfirm();
    _guessTarget = null;
    _chatState = ChatState.idle;
    _robot.gameBadge = '';
  }

  // ---------- Geri sayım ----------

  /// [arg] "yyyy-AA-GG" veya "AA-GG" (her yıl). [template] içinde {kalan} gün sayısıdır.
  String countdownText(String arg, String? template) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? target = parseDay(arg.trim());
    if (target == null) {
      final m = RegExp(r'^\s*(\d{1,2})-(\d{1,2})\s*$').firstMatch(arg);
      if (m != null) {
        target = DateTime(now.year, int.parse(m.group(1)!), int.parse(m.group(2)!));
        if (target.isBefore(today)) target = DateTime(now.year + 1, target.month, target.day);
      }
    }
    if (target == null) return 'Bu geri sayımın tarihi ayarlanmamış.';
    final days = DateTime.utc(target.year, target.month, target.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    if (days < 0) return 'O gün geçti!';
    if (days == 0) return 'O gün bugün!';
    final t = (template == null || template.trim().isEmpty) ? '{kalan} kaldı!' : template;
    return t.replaceAll('{kalan} gün', '{kalan}').replaceAll('{kalan}', '$days gün');
  }

  // ---------- Ekran panosu ----------

  Future<void> readNotices({String? intro}) async {
    final notices = _p.screen.notices.where((n) => n.trim().isNotEmpty).toList();
    if (notices.isEmpty) {
      await say(intro ?? 'Panomda şu an bir yazı yok.', emotion: Emotion.neutral);
      return;
    }
    await say('${intro ?? 'Panodaki yazılar:'} ${notices.join('. ')}', emotion: Emotion.happy);
  }

  /// Yüze dokunma / basılı tutma gibi ayarlanabilir eylemler.
  Future<void> runTouchAction(String action) async {
    if (_robot.isSleeping) return;
    switch (action) {
      case 'touchReaction':
        if (_p.feature('touchReactions')) {
          await touchReaction();
        } else {
          _robot.setEmotion(Emotion.love, hold: const Duration(milliseconds: 1500));
        }
        break;
      case 'greet':
        await say(_profiles.pick(_p.conversation.greetings, fallback: '{selam}!'), emotion: Emotion.happy);
        break;
      case 'joke':
        await say(_profiles.pick(_p.conversation.jokes, fallback: 'Şu an aklıma şaka gelmedi!'), emotion: Emotion.laughing);
        break;
      case 'fact':
        await tellFact();
        break;
      case 'quiz':
        await startQuiz();
        break;
      case 'riddle':
        await startQuiz(category: 'Bilmece', count: 1);
        break;
      case 'guess':
        await startGuessGame();
        break;
      case 'time':
        await say('Saat {saat}.', emotion: Emotion.happy);
        break;
      case 'song':
        final song = _music.defaultSong();
        if (_p.feature('music') && song != null && _profiles.songAvailable(song)) {
          _lastBotMessage = '♪ ${song.name} ♪';
          notifyListeners();
          await _music.play(song);
        } else {
          await say('Şarkım henüz yüklenmedi.', emotion: Emotion.sad);
        }
        break;
      case 'notice':
        await readNotices();
        break;
    }
  }

  // ---------- Günün bilgisi ----------

  final List<int> _recentFacts = [];

  /// Bilgi listesinden (son söylenenleri tekrarlamadan) bir bilgi seçer.
  String? pickFact() {
    final facts = _p.conversation.facts;
    if (facts.isEmpty) return null;
    final candidates = [for (var i = 0; i < facts.length; i++) if (!_recentFacts.contains(i)) i];
    final idx = (candidates.isEmpty ? List.generate(facts.length, (i) => i) : candidates)[
        _rng.nextInt(candidates.isEmpty ? facts.length : candidates.length)];
    _recentFacts.add(idx);
    while (_recentFacts.length > math.min(10, facts.length ~/ 2)) {
      _recentFacts.removeAt(0);
    }
    return facts[idx];
  }

  Future<void> tellFact({String? intro}) async {
    final fact = _p.feature('facts') ? pickFact() : null;
    if (fact == null) {
      await say('Şu an aklıma yeni bir bilgi gelmedi.', emotion: Emotion.thinking);
      return;
    }
    final lead = intro ?? _profiles.pick(_p.conversation.factIntros, fallback: 'Biliyor musun?');
    await say('$lead $fact', emotion: Emotion.surprised);
  }

  // ---------- Sayaç ----------

  Future<bool> _tryTimerRequest(String input) async {
    if (!_p.feature('timer')) return false;
    final n = TextMatcher.normalize(input);
    if (!RegExp(r'\b(sayac|zamanlayici|geri say|alarm)').hasMatch(n)) return false;
    if (RegExp(r'\b(iptal|kapat|durdur|bitir|sil)').hasMatch(n)) {
      _robot.cancelTimer();
      await say('Sayacı kapattım.', emotion: Emotion.happy);
      return true;
    }
    final num = TextMatcher.parseNumber(input);
    if (num == null || num <= 0) {
      if (_robot.timerActive) {
        final r = _robot.timerRemaining!;
        await say('Sayacın bitmesine ${_durationText(r)} var.', emotion: Emotion.happy);
      } else {
        await say('Kaç dakikalık sayaç kurayım? Örneğin "beş dakika sayaç kur" diyebilirsin.', emotion: Emotion.listening);
      }
      return true;
    }
    final d = RegExp(r'\bsaniye').hasMatch(n)
        ? Duration(seconds: num)
        : RegExp(r'\bsaat').hasMatch(n)
            ? Duration(hours: num)
            : Duration(minutes: num);
    await startTimer(d);
    return true;
  }

  static String _durationText(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    if (m == 0) return '$s saniye';
    if (s == 0 || m >= 10) return '$m dakika';
    return '$m dakika $s saniye';
  }

  Future<void> startTimer(Duration d, {String? reply}) async {
    if (!_p.feature('timer')) {
      await say('Sayaç özelliğim kapalı.', emotion: Emotion.sad);
      return;
    }
    final clamped = d > const Duration(hours: 3) ? const Duration(hours: 3) : d;
    if (clamped.inSeconds < 5) return;
    _robot.startTimer(clamped);
    stats?.event('timer');
    final text = (reply ?? _profiles.pick(_p.conversation.timerStartReplies, fallback: 'Tamam, {sure} sayaç kurdum.'))
        .replaceAll('{sure}', _durationText(clamped));
    await say(text, emotion: Emotion.happy);
  }

  /// Süre bitince zamanlayıcıdan çağrılır.
  Future<void> timerFinished() async {
    _robot.cancelTimer();
    await say(_profiles.pick(_p.conversation.timerEndPhrases, fallback: 'Süre doldu!'), emotion: Emotion.surprised);
  }

  // ---------- Dokunma tepkisi ----------

  Future<void> touchReaction() async {
    if (!_p.feature('touchReactions') || _voice.state == VoiceState.speaking || _robot.isSleeping) return;
    stats?.event('touch');
    _robot.markInteraction();
    final text = _profiles.pick(_p.conversation.touchReactions, fallback: 'Hihi, gıdıklanıyorum!');
    await say(text, emotion: Emotion.love);
  }
}

class _QuizRound {
  final String question;
  final List<String> answers;
  final String explanation;
  final int? number;
  _QuizRound(this.question, this.answers, this.explanation, {this.number});
}
