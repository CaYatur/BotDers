import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/bot_profile.dart';
import '../models/face_config.dart';
import 'chat_service.dart';
import 'music_service.dart';
import 'profile_service.dart';
import 'remote_panel_page.dart';
import 'robot_state.dart';
import 'scheduler_service.dart';
import 'storage_service.dart';
import 'voice_service.dart';
import 'stats_service.dart';
import 'presence_service.dart';

/// Aynı Wi-Fi ağındaki bir bilgisayar ya da telefondan tarayıcıyla robotu yönetmek için
/// küçük bir web paneli. İnternete açılmaz; yalnız yerel ağdan erişilir.
/// Giriş: kullanıcı adı herhangi bir şey, şifre = yönetim paneli şifresi.
class RemotePanelService extends ChangeNotifier {
  final StorageService _storage;
  final ProfileService _profiles;
  final ChatService _chat;
  final MusicService _music;
  final RobotState _robot;
  final SchedulerService _scheduler;
  final VoiceService _voice;

  RemotePanelService(this._storage, this._profiles, this._chat, this._music, this._robot, this._scheduler, this._voice);

  StatsService? stats;
  PresenceService? presence;

  /// Sensörlerin (ESP32) şifre yerine kullandığı anahtar. Cihaza özeldir, profil dosyasına girmez.
  String _sensorKey = '';
  String get sensorKey => _sensorKey;

  Future<void> loadSensorKey() async {
    final box = await _storage.openRawBox('botProfile');
    var k = box.get('sensorKey');
    if (k is! String || k.length < 8) {
      k = _randomKey();
      await box.put('sensorKey', k);
    }
    _sensorKey = k;
  }

  Future<void> regenerateSensorKey() async {
    _sensorKey = _randomKey();
    final box = await _storage.openRawBox('botProfile');
    await box.put('sensorKey', _sensorKey);
    notifyListeners();
  }

  static String _randomKey() {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
  }

  HttpServer? _server;
  bool get running => _server != null;
  int get port => _server?.port ?? _profiles.profile.remotePort;
  String error = '';
  List<String> addresses = [];

  int _failedLogins = 0;
  DateTime _lockedUntil = DateTime.fromMillisecondsSinceEpoch(0);

  static const int _maxUpload = 60 * 1024 * 1024; // 60 MB

  /// Yalnız kapı sensörü için mi açık (yönetim sayfaları kapalı)?
  bool get sensorOnly => !_profiles.feature('remotePanel') && _profiles.feature('presenceSensor');

  /// Profildeki "remotePanel" ve "presenceSensor" özelliklerine göre başlatır ya da durdurur.
  /// Sensör tek başına açıksa sunucu yalnız sensör adresine cevap verir.
  Future<void> sync() async {
    final want = _profiles.feature('remotePanel') || _profiles.feature('presenceSensor');
    if (want && !running) {
      await start();
    } else if (!want && running) {
      await stop();
    } else if (want && running && _server!.port != _profiles.profile.remotePort) {
      await stop();
      await start();
    }
  }

  Future<void> start() async {
    if (kIsWeb) return;
    error = '';
    if (_storage.isDefaultPassword && !sensorOnly) {
      error = 'Önce yönetim şifresini değiştirin (1234 ile uzaktan erişim açılmaz).';
      notifyListeners();
      return;
    }
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, _profiles.profile.remotePort, shared: true);
      _server!.listen(_handle, onError: (e) => debugPrint('Uzaktan panel hata: $e'));
      await refreshAddresses();
      debugPrint('Uzaktan panel açık: ${addresses.join(', ')}');
    } catch (e) {
      _server = null;
      error = 'Başlatılamadı: $e';
    }
    notifyListeners();
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    notifyListeners();
  }

  Future<void> refreshAddresses() async {
    final list = <String>[];
    try {
      for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final a in ni.addresses) {
          if (!a.isLoopback) list.add('http://${a.address}:$port');
        }
      }
    } catch (_) {}
    addresses = list;
    notifyListeners();
  }

  // ---------------- İstekler ----------------

  bool _authorized(HttpRequest req) {
    final h = req.headers.value(HttpHeaders.authorizationHeader);
    if (h == null || !h.startsWith('Basic ')) return false;
    try {
      final decoded = utf8.decode(base64.decode(h.substring(6)));
      final i = decoded.indexOf(':');
      final pass = i >= 0 ? decoded.substring(i + 1) : decoded;
      return _storage.checkPassword(pass);
    } catch (_) {
      return false;
    }
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    res.headers.set('Cache-Control', 'no-store');
    try {
      if (DateTime.now().isBefore(_lockedUntil)) {
        res.statusCode = 429;
        res.write('Çok fazla hatalı giriş. Biraz sonra tekrar deneyin.');
        await res.close();
        return;
      }
      // Sensörler (ESP32 vb.) şifre yerine anahtarla gelir.
      if (req.uri.path == '/api/presence' && _sensorKey.isNotEmpty && req.uri.queryParameters['key'] == _sensorKey) {
        final sensor = req.uri.queryParameters['sensor'] ?? 'motion';
        res.write(presence?.sensorEvent(sensor) ?? 'yok');
        await res.close();
        return;
      }
      if (sensorOnly) {
        res.statusCode = 404;
        res.write('Uzaktan yönetim kapalı');
        await res.close();
        return;
      }
      if (!_authorized(req)) {
        if (req.headers.value(HttpHeaders.authorizationHeader) != null) {
          _failedLogins++;
          if (_failedLogins >= 8) {
            _failedLogins = 0;
            _lockedUntil = DateTime.now().add(const Duration(minutes: 2));
          }
        }
        res.statusCode = 401;
        res.headers.set(HttpHeaders.wwwAuthenticateHeader, 'Basic realm="Robot Yonetim", charset="UTF-8"');
        res.write('Giriş gerekli');
        await res.close();
        return;
      }
      _failedLogins = 0;
      await _route(req, res);
    } catch (e) {
      try {
        res.statusCode = 500;
        _json(res, {'ok': false, 'error': e.toString()});
      } catch (_) {}
    }
    try {
      await res.close();
    } catch (_) {}
  }

  void _json(HttpResponse res, Object data) {
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(data));
  }

  Future<Uint8List> _body(HttpRequest req) async {
    final b = BytesBuilder(copy: false);
    await for (final chunk in req) {
      b.add(chunk);
      if (b.length > _maxUpload) throw Exception('Dosya çok büyük');
    }
    return b.takeBytes();
  }

  Future<Map<String, dynamic>> _jsonBody(HttpRequest req) async {
    final bytes = await _body(req);
    if (bytes.isEmpty) return {};
    final v = jsonDecode(utf8.decode(bytes));
    return v is Map<String, dynamic> ? v : {};
  }

  Future<void> _route(HttpRequest req, HttpResponse res) async {
    final path = req.uri.path;
    final m = req.method;
    final p = _profiles.profile;

    if (m == 'GET' && (path == '/' || path == '/index.html')) {
      res.headers.contentType = ContentType.html;
      res.write(remotePanelHtml);
      return;
    }

    if (m == 'GET' && path == '/api/status') {
      final next = _scheduler.nextAnnouncement();
      _json(res, {
        'botName': p.botName,
        'voice': _voice.state.name,
        'sleeping': _robot.isSleeping,
        'manualSleep': _robot.manualSleep,
        'announcing': _robot.announcing,
        'music': _music.isActive ? _music.current?.name : null,
        'lastHeard': _chat.lastHeard,
        'lastMatch': _chat.lastMatchInfo,
        'lastBotMessage': _chat.lastBotMessage,
        'next': next == null ? null : '${next.time} ${next.label}',
        'time': DateTime.now().toIso8601String(),
        'songs': [
          for (final s in p.songs) {'id': s.id, 'name': s.name, 'ready': _profiles.songAvailable(s)}
        ],
        'announcements': [
          for (final a in _scheduler.allAnnouncements())
            {'id': a.id, 'label': a.label, 'time': a.time, 'enabled': a.enabled, 'days': ProfileService.daysLabel(a.days)}
        ],
        'emotions': Emotion.values.map((e) => e.name).toList(),
        'quickPhrases': p.quickPhrases,
        'timer': _robot.timerRemaining?.inSeconds,
        'game': _robot.gameBadge,
        'presence': presence == null
            ? null
            : {
                'status': presence!.status,
                'face': presence!.faceVisible,
                'last': presence!.lastEvent,
                'today': presence!.greetedToday,
              },
        'sensorKey': _sensorKey,
        'holiday': _scheduler.isHolidayToday(),
        'specialToday': p.feature('specialDays') ? p.specialDaysOn(DateTime.now()).map((d) => d.message).toList() : [],
        'features': {for (final f in allFeatures) f.key: p.featureSetting(f.key)},
        'featureTitles': {for (final f in allFeatures) f.key: f.title},
      });
      return;
    }

    if (m == 'POST' && path == '/api/feature') {
      final body = await _jsonBody(req);
      final key = body['key']?.toString() ?? '';
      if (!allFeatures.any((f) => f.key == key)) return _json(res, {'ok': false, 'error': 'Bilinmeyen özellik'});
      await _profiles.update((pp) => pp.features[key] = body['on'] == true);
      return _json(res, {'ok': true});
    }

    if (m == 'GET' && path == '/api/stats') {
      final st = stats;
      if (st == null) return _json(res, {'ok': false});
      final qaById = {for (final q in p.qa) q.id: q};
      _json(res, {
        'today': st.day(DateTime.now()),
        'week': st.lastDays(7),
        'unknown': [
          for (final u in st.unknownSorted().take(60)) {'text': u.text, 'count': u.count, 'last': u.last.toIso8601String()}
        ],
        'top': [
          for (final e in st.topQa(10))
            {'question': qaById[e.key]?.questions.firstOrNull ?? e.key, 'count': e.value}
        ],
      });
      return;
    }

    if (m == 'POST' && path == '/api/unknown/dismiss') {
      final body = await _jsonBody(req);
      stats?.dismissUnknown(body['text']?.toString() ?? '');
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path == '/api/unknown/add') {
      final body = await _jsonBody(req);
      final text = (body['text'] ?? '').toString().trim();
      final answer = (body['answer'] ?? '').toString().trim();
      if (text.isEmpty || answer.isEmpty) return _json(res, {'ok': false, 'error': 'Soru ve cevap gerekli'});
      await _profiles.update((pp) => pp.qa.add(QaItem(category: 'Öğrenilen', questions: [text], answers: [answer])));
      stats?.dismissUnknown(text);
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path == '/api/game') {
      final body = await _jsonBody(req);
      _robot.wakeFor(const Duration(minutes: 10));
      switch (body['type']) {
        case 'riddle':
          unawaited(_chat.startQuiz(category: 'Bilmece', count: 1));
          break;
        case 'math':
          unawaited(_chat.startQuiz(mathOnly: true));
          break;
        case 'fact':
          unawaited(_chat.tellFact());
          break;
        case 'guess':
          unawaited(_chat.startGuessGame());
          break;
        case 'notices':
          unawaited(_chat.readNotices());
          break;
        default:
          unawaited(_chat.startQuiz());
      }
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path == '/api/timer') {
      final body = await _jsonBody(req);
      if (body['cancel'] == true) {
        _robot.cancelTimer();
      } else {
        final minutes = (body['minutes'] as num?)?.toDouble() ?? 5;
        unawaited(_chat.startTimer(Duration(seconds: (minutes * 60).round())));
      }
      return _json(res, {'ok': true});
    }

    if ((m == 'POST' || m == 'GET') && path == '/api/presence') {
      final sensor = req.uri.queryParameters['sensor'];
      if (sensor != null) return _json(res, {'ok': true, 'result': presence?.sensorEvent(sensor)});
      final body = m == 'POST' ? await _jsonBody(req) : <String, dynamic>{};
      final ok = await presence?.trigger(body['mode']?.toString() ?? 'auto', source: 'panel') ?? false;
      return _json(res, {'ok': ok});
    }

    if (m == 'POST' && path == '/api/say') {
      final body = await _jsonBody(req);
      final text = (body['text'] ?? '').toString().trim();
      if (text.isEmpty) return _json(res, {'ok': false, 'error': 'Metin boş'});
      _robot.wakeFor(const Duration(minutes: 2));
      unawaited(_chat.say(text, emotion: emotionFromName(body['emotion']?.toString(), Emotion.happy)));
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path == '/api/ask') {
      final body = await _jsonBody(req);
      final text = (body['text'] ?? '').toString().trim();
      if (text.isEmpty) return _json(res, {'ok': false, 'error': 'Metin boş'});
      _robot.wakeFor(const Duration(minutes: 2));
      unawaited(_chat.handleTextInput(text));
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path == '/api/music/play') {
      final body = await _jsonBody(req);
      final song = p.songById(body['songId']?.toString()) ?? _music.defaultSong();
      if (song == null || !_profiles.songAvailable(song)) {
        return _json(res, {'ok': false, 'error': 'Şarkı dosyası yüklenmemiş'});
      }
      _robot.wakeFor(const Duration(minutes: 10));
      unawaited(_music.play(song));
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path == '/api/music/stop') {
      await _music.stop();
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path == '/api/emotion') {
      final body = await _jsonBody(req);
      _robot.setEmotion(emotionFromName(body['emotion']?.toString(), Emotion.happy),
          hold: Duration(seconds: (body['seconds'] as num?)?.toInt() ?? 6));
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path == '/api/sleep') {
      final body = await _jsonBody(req);
      final sleep = body['sleep'] == true;
      if (sleep) {
        if (!_robot.manualSleep) {
          _robot.manualSleep = true;
          _voice.suspendListening();
        }
      } else {
        if (_robot.manualSleep) {
          _robot.manualSleep = false;
          _voice.resumeListening();
        }
        _robot.wakeFor(const Duration(minutes: 30));
      }
      return _json(res, {'ok': true});
    }

    if (m == 'POST' && path.startsWith('/api/announce/')) {
      final id = path.substring('/api/announce/'.length);
      final a = _scheduler.allAnnouncements().where((x) => x.id == id).firstOrNull;
      if (a == null) return _json(res, {'ok': false, 'error': 'Duyuru bulunamadı'});
      unawaited(_scheduler.fire(a));
      return _json(res, {'ok': true});
    }

    if (m == 'GET' && path == '/api/profile') {
      return _json(res, p.toJson());
    }

    if (m == 'PUT' && path == '/api/profile') {
      final body = await _jsonBody(req);
      final np = BotProfile.fromJson(body);
      await _profiles.replace(np);
      return _json(res, {'ok': true});
    }

    if (m == 'GET' && path == '/api/export.zip') {
      final school = req.uri.queryParameters['school'] == '1';
      final bytes = _profiles.exportZip(includeSchool: school);
      res.headers.contentType = ContentType('application', 'zip');
      res.headers.set('Content-Disposition', 'attachment; filename="${_profiles.exportBaseName}.zip"');
      res.add(bytes);
      return;
    }

    if (m == 'POST' && path == '/api/import') {
      final name = req.headers.value('x-file-name') ?? 'profil.json';
      final keepSchool = req.uri.queryParameters['keepSchool'] == '1';
      final bytes = await _body(req);
      final r = await _profiles.importBytes(bytes, Uri.decodeComponent(name), keepSchool: keepSchool);
      return _json(res, {'ok': r.ok, 'message': r.message, 'missingSongs': r.missingSongs});
    }

    if (m == 'POST' && path == '/api/song') {
      final name = Uri.decodeComponent(req.headers.value('x-file-name') ?? 'sarki.mp3');
      final id = req.uri.queryParameters['id'];
      final bytes = await _body(req);
      final existing = id == null ? null : p.songById(id);
      if (bytes.isEmpty) return _json(res, {'ok': false, 'error': 'Dosya boş'});
      final song = await _profiles.addSongBytes(bytes, name, existing: existing);
      return _json(res, {'ok': true, 'id': song.id});
    }

    res.statusCode = 404;
    _json(res, {'ok': false, 'error': 'Bulunamadı'});
  }

  @override
  void dispose() {
    _server?.close(force: true);
    super.dispose();
  }
}
