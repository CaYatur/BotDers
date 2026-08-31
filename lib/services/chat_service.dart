import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../models/student.dart';
import 'storage_service.dart';
import 'schedule_service.dart';
import 'voice_service.dart';

enum ChatState {
  idle,
  waitingForName,
  waitingForLastName,
  processingSchedule,
}

enum PendingQueryType {
  none,
  todaySchedule,
  fullSchedule,
  weeklyOverview,
  lessonEnd,
  daySpecific,
}

class ChatService extends ChangeNotifier {
  final StorageService _storage;
  final ScheduleService _schedule;
  final VoiceService _voice;
  final _random = Random();

  ChatState _chatState = ChatState.idle;
  ChatState get chatState => _chatState;

  String _lastBotMessage = 'Merhaba! Ben BotDers, ders programını öğrenmek için bana adını söyle!';
  String get lastBotMessage => _lastBotMessage;

  String _partialFirstName = '';
  List<Student> _matchingStudents = [];

  // Pending query context - remembers what user asked before identifying
  PendingQueryType _pendingQueryType = PendingQueryType.none;
  int? _pendingDayOfWeek; // for daySpecific queries

  // Session-based student tracking
  Student? _activeStudent;
  DateTime? _lastInteractionTime;
  static const Duration _sessionTimeout = Duration(seconds: 15);
  Timer? _sessionTimer;

  Student? get activeStudent => _activeStudent;

  ChatService(this._storage, this._schedule, this._voice);

  void init() {
    _voice.onResult = _handleVoiceResult;
    // Periodic timer to check session timeout and notify UI
    _sessionTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _checkSessionTimeout();
    });
  }

  Future<void> greet() async {
    final greetings = [
      'Merhaba! Ben BotDers, ders programını öğrenmek için benimle konuş!',
      'Selamlar! Ben BotDers. Derslerin hakkında bilgi almak ister misin?',
      'Hey! Ben BotDers, sana yardımcı olmak için buradayım. Adını söyle yeter!',
    ];
    _lastBotMessage = greetings[_random.nextInt(greetings.length)];
    _chatState = ChatState.idle;
    notifyListeners();
    await _voice.speak(_lastBotMessage);
  }

  Future<void> startListening() async {
    await _voice.startListening();
  }

  Future<void> _handleVoiceResult(String text) async {
    if (text.trim().isEmpty) return;

    // Strip punctuation from STT output (e.g. trailing . , ! ?)
    String cleanedText = text.replaceAll(RegExp(r'[.,!?;:]+$'), '').trim();
    cleanedText = cleanedText.replaceAll(RegExp(r'^[.,!?;:]+'), '').trim();
    if (cleanedText.isEmpty) return;

    debugPrint('Voice result: $cleanedText (original: $text)');

    // Check session timeout
    _checkSessionTimeout();

    final normalizedInput = cleanedText.toLowerCase().trim();

    switch (_chatState) {
      case ChatState.idle:
        await _handleIdleState(normalizedInput, cleanedText);
        break;
      case ChatState.waitingForName:
        await _handleNameInput(normalizedInput, cleanedText);
        break;
      case ChatState.waitingForLastName:
        await _handleLastNameInput(normalizedInput, cleanedText);
        break;
      case ChatState.processingSchedule:
        break;
    }
  }

  Future<void> handleTextInput(String text) async {
    await _handleVoiceResult(text);
  }

  void _checkSessionTimeout() {
    if (_activeStudent != null && _lastInteractionTime != null) {
      if (DateTime.now().difference(_lastInteractionTime!) > _sessionTimeout) {
        debugPrint('Session timeout - clearing active student: ${_activeStudent!.fullName}');
        _activeStudent = null;
        _lastInteractionTime = null;
        _lastBotMessage = 'Merak etme, ders programını bulmak çok kolay. Sadece adını söyle!';
        _chatState = ChatState.idle;
        notifyListeners();
      }
    }
  }

  void _updateSessionTime() {
    _lastInteractionTime = DateTime.now();
  }

  Future<void> _handleIdleState(String normalized, String original) async {
    // Check for greetings first
    if (_containsGreeting(normalized)) {
      await _respondToGreeting(normalized);
      return;
    }

    // Check for casual conversation
    final casualResponse = _handleCasualChat(normalized);
    if (casualResponse != null) {
      _lastBotMessage = casualResponse;
      notifyListeners();
      await _voice.speak(_lastBotMessage);
      return;
    }

    // Check for "when do lessons end" type queries
    if (_containsLessonEndQuery(normalized)) {
      if (_activeStudent != null) {
        _updateSessionTime();
        final result = _schedule.getLastLessonEndTime(_activeStudent!.classId);
        _lastBotMessage = '${_activeStudent!.firstName}, $result';
        notifyListeners();
        await _voice.speak(_lastBotMessage);
      } else {
        _pendingQueryType = PendingQueryType.lessonEnd;
        _lastBotMessage = 'Derslerinin ne zaman bittiğini söylemem için adını söyle!';
        _chatState = ChatState.waitingForName;
        notifyListeners();
        await _voice.speak(_lastBotMessage);
      }
      return;
    }

    // Check for day-specific schedule query (e.g., "pazartesi dersleri ne")
    final dayQuery = _extractDayFromQuery(normalized);
    if (dayQuery != null) {
      if (_activeStudent != null) {
        _updateSessionTime();
        final result = _schedule.getScheduleForDay(_activeStudent!.classId, dayQuery);
        _lastBotMessage = '${_activeStudent!.firstName}, $result';
        notifyListeners();
        await _voice.speak(_lastBotMessage);
      } else {
        _pendingQueryType = PendingQueryType.daySpecific;
        _pendingDayOfWeek = dayQuery;
        _lastBotMessage = 'Hangi gün derslerini söylemem için adını söyle!';
        _chatState = ChatState.waitingForName;
        notifyListeners();
        await _voice.speak(_lastBotMessage);
      }
      return;
    }

    // Check for full schedule listing ("ders programlarımı söyle", "tüm derslerimi söyle")
    if (_containsFullScheduleQuery(normalized)) {
      if (_activeStudent != null) {
        _updateSessionTime();
        final result = _schedule.getWeeklyOverview(_activeStudent!.classId);
        _lastBotMessage = '${_activeStudent!.firstName}, işte tüm ders programın:\n$result';
        notifyListeners();
        await _voice.speak(_lastBotMessage);
      } else {
        _pendingQueryType = PendingQueryType.fullSchedule;
        _lastBotMessage = 'Tüm ders programını söylemem için adını söyle!';
        _chatState = ChatState.waitingForName;
        notifyListeners();
        await _voice.speak(_lastBotMessage);
      }
      return;
    }

    // Check for "which days / all days" query
    if (_containsWeeklyQuery(normalized)) {
      if (_activeStudent != null) {
        _updateSessionTime();
        final result = _schedule.getWeeklyOverview(_activeStudent!.classId);
        _lastBotMessage = '${_activeStudent!.firstName}, haftalık derslerin:\n$result';
        notifyListeners();
        await _voice.speak(_lastBotMessage);
      } else {
        _pendingQueryType = PendingQueryType.weeklyOverview;
        _lastBotMessage = 'Haftalık ders programı için adını söyle!';
        _chatState = ChatState.waitingForName;
        notifyListeners();
        await _voice.speak(_lastBotMessage);
      }
      return;
    }

    // If we have an active student session, check for schedule queries without name
    if (_activeStudent != null && _containsScheduleQuery(normalized)) {
      _updateSessionTime();
      await _processScheduleForStudent(_activeStudent!);
      return;
    }

    // Check if the user is asking about their schedule (with name extraction)
    if (_containsScheduleQuery(normalized)) {
      final extractedName = _extractNameFromQuery(normalized);
      if (extractedName != null) {
        await _handleNameInput(extractedName.toLowerCase(), extractedName);
      } else {
        // No name found - if active student, use them
        if (_activeStudent != null) {
          _updateSessionTime();
          await _processScheduleForStudent(_activeStudent!);
        } else {
          _lastBotMessage = 'Adını öğrenebilir miyim?';
          _chatState = ChatState.waitingForName;
          notifyListeners();
          await _voice.speak(_lastBotMessage);
        }
      }
      return;
    }

    // Try to find a student name in the input
    final student = _storage.findStudentByName(original);
    if (student != null) {
      await _processScheduleForStudent(student);
      return;
    }

    // Try firstName match - need to handle multiple matches
    final nameParts = original.trim().split(RegExp(r'\s+'));
    if (nameParts.isNotEmpty) {
      final firstNameMatches = _storage.findStudentsByFirstName(nameParts[0]);
      if (firstNameMatches.length > 1 && nameParts.length == 1) {
        // Multiple students with same first name, ask for last name
        _partialFirstName = nameParts[0];
        _matchingStudents = firstNameMatches;
        final names = firstNameMatches.map((s) => s.fullName).join(', ');
        _lastBotMessage = '$_partialFirstName adında birden fazla öğrenci var: $names. Soyadın ne?';
        _chatState = ChatState.waitingForLastName;
        notifyListeners();
        await _voice.speak(_lastBotMessage);
        return;
      }
    }

    // Fuzzy match: try matching student names with some tolerance
    final fuzzyMatch = _fuzzyFindStudent(normalized);
    if (fuzzyMatch != null) {
      await _processScheduleForStudent(fuzzyMatch);
      return;
    }

    // Default friendly response
    final defaults = [
      'Sana nasıl yardımcı olabilirim? Ders programını öğrenmek için adını söyle!',
      'Hmm, anlayamadım. Adını söylersen ders programını bulabilirim!',
      'Adını söylersen ders programına birlikte bakabiliriz!',
    ];
    _lastBotMessage = defaults[_random.nextInt(defaults.length)];
    _chatState = ChatState.idle;
    notifyListeners();
    await _voice.speak(_lastBotMessage);
  }

  Future<void> _respondToGreeting(String normalized) async {
    // Different greeting responses
    final responses = <String>[];

    if (normalized.contains('günaydın')) {
      responses.addAll([
        'Günaydın! Bugün derslerine bakalım mı?',
        'Günaydınnn! Güzel bir gün olacak. Ders programını görmek ister misin?',
      ]);
    } else if (normalized.contains('iyi akşamlar')) {
      responses.addAll([
        'İyi akşamlar! Yarın ki derslerine bakmak ister misin?',
        'İyi akşamlar, yarın hazırlıklı ol diye ders programına bakabiliriz!',
      ]);
    } else if (normalized.contains('nasılsın') || normalized.contains('naber') || normalized.contains('napıyorsun')) {
      responses.addAll([
        'İyiyim, teşekkür ederim! Sen nasılsın? Ders programına bakmak ister misin?',
        'Çok iyiyim! Sana yardımcı olmayı bekliyordum. Derslerin hakkında konuşalım mı?',
        'Süper! Her zaman hazırım. Bugün hangi derslerin var merak ediyor musun?',
      ]);
    } else if (normalized.contains('selam')) {
      responses.addAll([
        'Selaaam! Nasılsın? Ders programını merak ediyor musun?',
        'Selam selam! Bugün derslerine bakalım mı?',
        'Selamlar! Ben BotDers, ders programın için buradayım!',
      ]);
    } else if (normalized.contains('merhaba') || normalized.contains('hey')) {
      responses.addAll([
        'Merhaba! Sana nasıl yardımcı olabilirim?',
        'Merhaba! Ders programını öğrenmek için adını söylemen yeterli!',
        'Heyy! Bugün ne dersimiz var bakalım mı?',
      ]);
    } else {
      responses.addAll([
        'Merhaba! Ders programını öğrenmek istersen bana söyle!',
        'Selam! Derslerin hakkında bilgi almak ister misin?',
      ]);
    }

    _lastBotMessage = responses[_random.nextInt(responses.length)];
    notifyListeners();
    await _voice.speak(_lastBotMessage);
  }

  String? _handleCasualChat(String normalized) {
    // Thank you
    if (normalized.contains('teşekkür') || normalized.contains('sağol') || normalized.contains('sağ ol')) {
      final responses = [
        'Rica ederim! Başka bir şey sorabilirsin.',
        'Ne demek, her zaman buradayım!',
        'Rica ederim! İyi dersler!',
        'Bir şey değil! Başka nasıl yardımcı olabilirim?',
      ];
      return responses[_random.nextInt(responses.length)];
    }

    // Goodbye
    if (normalized.contains('güle güle') || normalized.contains('hoşça kal') ||
        normalized.contains('görüşürüz') || normalized.contains('bye') ||
        normalized.contains('bb') || normalized.contains('hoşçakal')) {
      final responses = [
        'Görüşürüz! İyi dersler!',
        'Hoşça kal! Tekrar konuşuruz!',
        'Güle güle! İyi günler!',
        'Bay bay! Yarın yine buradayım!',
      ];
      return responses[_random.nextInt(responses.length)];
    }

    // Who are you
    if (normalized.contains('kimsin') || normalized.contains('sen nesin') || normalized.contains('adın ne')) {
      return 'Ben BotDers! Ders programını söyleyen sevimli bir asistanım. Adını söylersen derslerini bulabilirim!';
    }

    // What can you do
    if (normalized.contains('ne yapabilirsin') || normalized.contains('neler yapabilirsin') ||
        normalized.contains('ne işe yararsın') || normalized.contains('ne biliyorsun')) {
      return 'Ders programını söyleyebilirim! Adını söyle, hangi dersin olduğunu, ne zaman başlayacağını bulayım. Ayrıca şaka da yapabilirim!';
    }

    // Jokes / fun
    if (normalized.contains('şaka') || normalized.contains('fıkra') || normalized.contains('espri') ||
        normalized.contains('güldür') || normalized.contains('komik')) {
      final jokes = [
        'Matematik kitabı neden üzgündür? Çünkü çok fazla problemi vardır!',
        'Öğretmen: Bu ödevin babanın el yazısına benziyor. Öğrenci: Normal, onun kalemini kullandım!',
        'Hangi ders en soğuk? Buz gibi tarih!',
        'Neden bilgisayarlar asla üşümez? Çünkü Windows\'ları vardır!',
        'En güzel ders hangisi? Müzik, çünkü notları var!',
        'Matematik sınavında ne yenir? Logoritma!',
        'Kalem defteri neden sevmez? Çünkü sürekli üstüne yazıyor!',
        'Araba neden okula gider? Benzin almak için değil, eğitim almak için!',
        'Öğretmen: Kim cevabı bilir? Tüm sınıf: Arka sıradaki arkadaş!',
      ];
      return jokes[_random.nextInt(jokes.length)];
    }

    // Compliments
    if (normalized.contains('çok iyisin') || normalized.contains('harikasın') ||
        normalized.contains('süpersin') || normalized.contains('aferin') ||
        normalized.contains('seviyorum') || normalized.contains('güzelsin') ||
        normalized.contains('tatlısın') || normalized.contains('müthişsin')) {
      final responses = [
        'Çok teşekkür ederim! Sen de harikasın!',
        'Ohh, çok tatlısın! Sana yardımcı olabildiğime sevindim!',
        'Teşekkürler, sen de çok iyisin! Beraber çalışmak güzel!',
        'Utandım! Ama çok mutlu oldum, teşekkürler!',
      ];
      return responses[_random.nextInt(responses.length)];
    }

    // Help
    if (normalized.contains('yardım') || normalized.contains('nasıl kullanılır') || normalized.contains('nasıl çalışır')) {
      return 'Adını söyle, ben de sana bugünkü ders programını söyleyeyim! Merak etme, çok kolay! Ayrıca şaka istersen "şaka yap" de!';
    }

    // How old are you / age
    if (normalized.contains('kaç yaşındasın') || normalized.contains('yaşın kaç') || normalized.contains('kaçında')) {
      return 'Ben bir robotum, yaşım yok! Ama sen kaç yaşında olursan ol, derslerini biliyorum!';
    }

    // Favorite
    if (normalized.contains('en sevdiğin') || normalized.contains('favori')) {
      if (normalized.contains('ders')) {
        final fav = ['Matematik', 'Bilişim', 'Fen Bilimleri', 'Müzik'];
        return 'En sevdiğim ders ${fav[_random.nextInt(fav.length)]}! Senin en sevdiğin hangisi?';
      }
      if (normalized.contains('renk')) return 'En sevdiğim renk mavi! Sen hangi rengi seversin?';
      if (normalized.contains('yemek')) return 'Ben robot olduğum için yemek yemem ama pizza çok güzel görünüyor!';
      return 'Hmm, en sevdiğim şey sana yardımcı olmak!';
    }

    // Weather
    if (normalized.contains('hava nasıl') || normalized.contains('hava durumu')) {
      return 'Ben hava durumunu bilemem ama pencereden bakabilirsin! Ama ders programını söyleyebilirim!';
    }

    // Time
    if (normalized.contains('saat kaç') || normalized.contains('saati')) {
      final now = DateTime.now();
      return 'Saat ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}. Ders programına bakmak ister misin?';
    }

    // Day
    if (normalized.contains('bugün günlerden ne') || normalized.contains('bugün hangi gün') || normalized.contains('ne günü')) {
      final days = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
      final today = DateTime.now().weekday;
      return 'Bugün ${days[today - 1]}! Ders programına bakmak ister misin?';
    }

    // Bored
    if (normalized.contains('sıkıldım') || normalized.contains('sıkılıyorum') || normalized.contains('can sıkıntısı')) {
      final responses = [
        'Sıkılma! Bir şaka istersen "şaka yap" de!',
        'Ders çalışmaya ne dersin? Birlikte eğlenceli olur!',
        'Hmm, ders programına bakıp hazırlanmaya ne dersin?',
      ];
      return responses[_random.nextInt(responses.length)];
    }

    // Hungry
    if (normalized.contains('aç') && (normalized.contains('çok') || normalized.contains('karnım'))) {
      return 'Karnın acıkmış! Teneffüste bir şeyler ye. Ama önce dersine bak!';
    }

    // Sleepy / tired
    if (normalized.contains('uyku') || normalized.contains('uykum') || normalized.contains('yorgunum') || normalized.contains('uykulu')) {
      return 'Biraz yorgun musun? Derin bir nefes al ve dersine konsantre ol, biter bitmez dinlenirsin!';
    }

    // Teacher
    if (normalized.contains('öğretmen') && (normalized.contains('sev') || normalized.contains('en iyi'))) {
      return 'Bütün öğretmenler çok değerli! Onlara teşekkür etmeyi unutma!';
    }

    // Love / friendship
    if (normalized.contains('arkadaş') || (normalized.contains('seni') && normalized.contains('sev'))) {
      return 'Ben de seni çok severim! En iyi arkadaşınım ben!';
    }

    // Evet / hayır
    if (normalized == 'evet' || normalized == 'olur' || normalized == 'tamam') {
      return 'Harika! Adını söyle, ders programına bakalım!';
    }

    if (normalized == 'hayır' || normalized == 'yok' || normalized == 'istemiyorum') {
      return 'Tamam, ihtiyacın olursa buradayım!';
    }

    // Good morning / good night patterns
    if (normalized.contains('iyi geceler')) {
      return 'İyi geceler! Yarınki derslerine hazırlıklı ol, iyi uykular!';
    }

    return null;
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
      _lastBotMessage = 'Adını anlayamadım, tekrar söyler misin?';
      notifyListeners();
      await _voice.speak(_lastBotMessage);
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
      _lastBotMessage = '$firstName adında bir öğrenci bulamadım. Tekrar söyler misin?';
      notifyListeners();
      await _voice.speak(_lastBotMessage);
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
    _lastBotMessage = '$firstName adında birden fazla öğrenci var: $names. Soyadını söyler misin?';
    _chatState = ChatState.waitingForLastName;
    notifyListeners();
    await _voice.speak(_lastBotMessage);
  }

  Future<void> _handleLastNameInput(String normalized, String original) async {
    String lastName = original.trim();
    lastName = lastName.replaceAll(RegExp(r'soyadım\s*', caseSensitive: false), '');
    // Strip punctuation
    lastName = lastName.replaceAll(RegExp(r'[.,!?;:]+'), '').trim();

    if (lastName.isEmpty) {
      _lastBotMessage = 'Soyadını anlayamadım, tekrar söyler misin?';
      notifyListeners();
      await _voice.speak(_lastBotMessage);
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
        if (s.lastName.toLowerCase() == normalizedLast) {
          found = s;
          break;
        }
      }
      if (found != null) {
        await _processScheduleForStudent(found);
      } else {
        _lastBotMessage = '$_partialFirstName $lastName adında bir öğrenci bulamadım. Baştan deneyelim, adın ne?';
        _chatState = ChatState.waitingForName;
        notifyListeners();
        await _voice.speak(_lastBotMessage);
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

    switch (pendingType) {
      case PendingQueryType.fullSchedule:
        final result = _schedule.getWeeklyOverview(student.classId);
        _lastBotMessage = '${student.firstName}, işte tüm ders programın:\n$result';
        break;
      case PendingQueryType.weeklyOverview:
        final result = _schedule.getWeeklyOverview(student.classId);
        _lastBotMessage = '${student.firstName}, haftalık derslerin:\n$result';
        break;
      case PendingQueryType.lessonEnd:
        final result = _schedule.getLastLessonEndTime(student.classId);
        _lastBotMessage = '${student.firstName}, $result';
        break;
      case PendingQueryType.daySpecific:
        if (pendingDay != null) {
          final result = _schedule.getScheduleForDay(student.classId, pendingDay);
          _lastBotMessage = '${student.firstName}, $result';
        } else {
          final result = _schedule.getScheduleInfoForStudent(student);
          _lastBotMessage = '${student.firstName}, ${result.message}';
        }
        break;
      default:
        final result = _schedule.getScheduleInfoForStudent(student);
        _lastBotMessage = '${student.firstName}, ${result.message}';
    }

    _chatState = ChatState.idle;
    notifyListeners();
    await _voice.speak(_lastBotMessage);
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

  bool _containsGreeting(String text) {
    final greetings = [
      'merhaba', 'selam', 'hey', 'günaydın', 'iyi günler',
      'iyi akşamlar', 'naber', 'nasılsın', 'hoşgeldin',
      'hello', 'hi', 'selamun', 'selamlar', 'iyi geceler',
      'napıyorsun', 'ne yapıyorsun',
    ];
    return greetings.any((g) => text.contains(g));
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

  int? _extractDayFromQuery(String text) {
    final dayMap = {
      'pazartesi': 1, 'salı': 2, 'çarşamba': 3, 'perşembe': 4,
      'cuma': 5, 'cumartesi': 6, 'pazar': 7,
    };
    // Check for "yarın" (tomorrow)
    if (text.contains('yarın')) {
      return (DateTime.now().weekday % 7) + 1;
    }
    for (final entry in dayMap.entries) {
      if (text.contains(entry.key)) return entry.value;
    }
    return null;
  }

  void reset() {
    _chatState = ChatState.idle;
    _lastBotMessage = 'Merhaba! Ben BotDers, ders programını öğrenmek için benimle konuş!';
    _partialFirstName = '';
    _matchingStudents = [];
    _activeStudent = null;
    _lastInteractionTime = null;
    _pendingQueryType = PendingQueryType.none;
    _pendingDayOfWeek = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    super.dispose();
  }
}
