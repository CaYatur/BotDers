import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../models/bot_profile.dart';
import '../models/face_config.dart';
import 'music_service.dart';
import 'profile_service.dart';
import 'robot_state.dart';
import 'stats_service.dart';
import 'voice_service.dart';

/// Gelen-gideni fark edip selam verir.
///
/// * Kamera: tabletin ön kamerasıyla cihaz içinde yüz algılama (Google ML Kit). Görüntü
///   kaydedilmez, hiçbir yere gönderilmez; sadece "önümde yüz var mı" bilgisi kullanılır.
/// * Sensör: ESP32 + PIR gibi bir cihaz yerel ağdan /api/presence adresine haber verir.
///   İki sensörle (A ve B) hangisinin önce tetiklendiğine bakılarak gelen/giden ayrılır.
class PresenceService extends ChangeNotifier {
  final ProfileService _profiles;
  final RobotState _robot;
  final VoiceService _voice;
  final MusicService _music;
  StatsService? stats;

  PresenceService(this._profiles, this._robot, this._voice, this._music);

  /// Selamı sohbet servisi üzerinden söyletmek için (main.dart bağlar).
  Future<void> Function(String text, Emotion emotion)? greetHook;

  BotProfile get _p => _profiles.profile;
  PresenceSettings get _cfg => _p.presence;

  // ---------- Durum ----------
  String status = 'Kapalı';
  bool faceVisible = false;
  int faceCount = 0;
  DateTime? _lastFaceSeen;
  DateTime _lastGreet = DateTime.fromMillisecondsSinceEpoch(0);
  String lastEvent = '';

  /// En yakın yüzün görüntüdeki yeri (-1..1, kameranın gördüğü gibi). Gözler bakışı buna göre çevirir.
  Offset? faceCenter;
  DateTime faceCenterAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Son 1,5 saniyede görülen yüzün yeri; yoksa null.
  Offset? get recentFace =>
      faceVisible && DateTime.now().difference(faceCenterAt).inMilliseconds < 1500 ? faceCenter : null;
  int greetedToday = 0;
  String _greetedDay = '';

  static bool get cameraSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  // ---------- Kamera ----------
  CameraController? _controller;
  CameraController? get controller => _controller;
  CameraDescription? _camera;
  FaceDetector? _detector;
  bool _processing = false;
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);
  bool _starting = false;

  /// Özellik anahtarına ve uyku durumuna göre kamerayı açar/kapatır.
  Future<void> sync() async {
    final want = _p.feature('presenceCamera') && !_robot.isSleeping;
    if (want && _controller == null) {
      await _startCamera();
    } else if (!want && _controller != null) {
      await _stopCamera(reason: _p.feature('presenceCamera') ? 'Uykuda (kamera kapalı)' : 'Kapalı');
    } else if (!want) {
      _setStatus(_p.feature('presenceCamera') ? 'Uykuda (kamera kapalı)' : 'Kapalı');
    }
  }

  void _setStatus(String s) {
    if (status == s) return;
    status = s;
    notifyListeners();
  }

  Future<void> _startCamera() async {
    if (_starting) return;
    if (!cameraSupported) {
      _setStatus('Bu cihazda kamerayla algılama yok (sadece Android/iOS tablet)');
      return;
    }
    _starting = true;
    try {
      _setStatus('Kamera açılıyor…');
      final cams = await availableCameras();
      if (cams.isEmpty) {
        _setStatus('Kamera bulunamadı');
        return;
      }
      _camera = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.front, orElse: () => cams.first);
      final c = CameraController(
        _camera!,
        ResolutionPreset.low,
        enableAudio: false, // mikrofon konuşma tanımaya ait
        imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await c.initialize();
      _detector ??= FaceDetector(
        options: FaceDetectorOptions(performanceMode: FaceDetectorMode.fast, minFaceSize: 0.05),
      );
      _controller = c;
      await c.startImageStream(_onImage);
      _setStatus('Çalışıyor');
    } on CameraException catch (e) {
      final denied = e.code.toLowerCase().contains('denied') || e.code.toLowerCase().contains('permission');
      _setStatus(denied ? 'Kamera izni verilmedi (Ayarlar > Uygulamalar > izinler)' : 'Kamera açılamadı: ${e.code}');
      await _disposeController();
    } catch (e) {
      _setStatus('Kamera açılamadı: $e');
      await _disposeController();
    } finally {
      _starting = false;
    }
  }

  Future<void> _disposeController() async {
    final c = _controller;
    _controller = null;
    try {
      if (c != null && c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    try {
      await c?.dispose();
    } catch (_) {}
  }

  Future<void> _stopCamera({String reason = 'Kapalı'}) async {
    await _disposeController();
    faceVisible = false;
    faceCount = 0;
    _setStatus(reason);
  }

  static const _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  InputImageRotation _rotation() {
    final manual = _cfg.cameraRotation;
    if (manual >= 0) return InputImageRotationValue.fromRawValue(manual) ?? InputImageRotation.rotation0deg;
    final sensor = _camera?.sensorOrientation ?? 0;
    if (Platform.isIOS) return InputImageRotationValue.fromRawValue(sensor) ?? InputImageRotation.rotation0deg;
    final dev = _orientations[_controller?.value.deviceOrientation] ?? 0;
    final comp = _camera?.lensDirection == CameraLensDirection.front ? (sensor + dev) % 360 : (sensor - dev + 360) % 360;
    return InputImageRotationValue.fromRawValue(comp) ?? InputImageRotation.rotation0deg;
  }

  /// Kameradan gelen kareyi ML Kit'in istediği biçime çevirir.
  /// Android'de yalnızca parlaklık (Y) katmanı kullanılır; yüz algılamaya renk gerekmez.
  InputImage? _toInputImage(CameraImage img) {
    final rotation = _rotation();
    final size = Size(img.width.toDouble(), img.height.toDouble());
    if (Platform.isIOS) {
      if (img.planes.isEmpty) return null;
      final p = img.planes.first;
      return InputImage.fromBytes(
        bytes: p.bytes,
        metadata: InputImageMetadata(size: size, rotation: rotation, format: InputImageFormat.bgra8888, bytesPerRow: p.bytesPerRow),
      );
    }
    if (img.planes.isEmpty) return null;
    final y = img.planes.first;
    final w = img.width, h = img.height;
    final out = Uint8List(w * h + (w * h) ~/ 2);
    final rowStride = y.bytesPerRow;
    if (rowStride == w) {
      out.setRange(0, w * h, y.bytes);
    } else {
      for (var r = 0; r < h; r++) {
        out.setRange(r * w, r * w + w, y.bytes, r * rowStride);
      }
    }
    out.fillRange(w * h, out.length, 128); // renk yok (gri)
    return InputImage.fromBytes(
      bytes: out,
      metadata: InputImageMetadata(size: size, rotation: rotation, format: InputImageFormat.nv21, bytesPerRow: w),
    );
  }

  void _onImage(CameraImage img) {
    final now = DateTime.now();
    if (_processing || now.difference(_lastFrame).inMilliseconds < _cfg.scanIntervalMs) return;
    _processing = true;
    _lastFrame = now;
    _process(img).whenComplete(() => _processing = false);
  }

  Future<void> _process(CameraImage img) async {
    try {
      final input = _toInputImage(img);
      if (input == null || _detector == null) return;
      final faces = await _detector!.processImage(input);
      final rot = input.metadata?.rotation ?? InputImageRotation.rotation0deg;
      final sideways = rot == InputImageRotation.rotation90deg || rot == InputImageRotation.rotation270deg;
      final frameWidth = (sideways ? img.height : img.width).toDouble();
      final frameHeight = (sideways ? img.width : img.height).toDouble();
      final nearFaces = faces.where((f) => f.boundingBox.width / frameWidth >= _cfg.minFaceSize).toList();
      if (nearFaces.isNotEmpty) {
        nearFaces.sort((a, b) => b.boundingBox.width.compareTo(a.boundingBox.width));
        final c = nearFaces.first.boundingBox.center;
        faceCenter = Offset((c.dx / frameWidth) * 2 - 1, (c.dy / frameHeight) * 2 - 1);
        faceCenterAt = DateTime.now();
      }
      _onFaces(nearFaces.length);
    } catch (e) {
      debugPrint('Yüz algılama hatası: $e');
    }
  }

  void _onFaces(int count) {
    final now = DateTime.now();
    final visible = count > 0;
    final wasAway = _lastFaceSeen == null || now.difference(_lastFaceSeen!).inSeconds >= _cfg.absenceSeconds;
    if (visible) {
      if (!faceVisible && wasAway) {
        trigger('auto', source: 'kamera');
      }
      _lastFaceSeen = now;
    }
    if (visible != faceVisible || count != faceCount) {
      faceVisible = visible;
      faceCount = count;
      notifyListeners();
    }
  }

  // ---------- Sensörler ----------
  DateTime? _aAt;
  DateTime? _bAt;

  /// Uzaktan panelden gelen sensör olayı: "a", "b" veya "motion".
  /// Döndürdüğü metin, sensöre cevap olarak yazılır.
  String sensorEvent(String id) {
    if (!_p.feature('presenceSensor')) return 'kapalı';
    final now = DateTime.now();
    final sensor = id.toLowerCase().trim();
    lastEvent = 'Sensör $sensor • ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    notifyListeners();
    if (_cfg.sensorMode != 'direction' || (sensor != 'a' && sensor != 'b')) {
      trigger('auto', source: 'sensör');
      return 'tamam';
    }
    final window = Duration(milliseconds: _cfg.directionWindowMs);
    final first = sensor == 'a' ? _bAt : _aAt; // diğer sensör ne zaman tetiklendi
    if (first != null && now.difference(first) <= window) {
      // Diğer sensör önce tetiklenmiş: yön belli oldu.
      final aThenB = sensor == 'b';
      final arrive = _cfg.swapDirection ? !aThenB : aThenB;
      _aAt = null;
      _bAt = null;
      trigger(arrive ? 'arrive' : 'depart', source: 'sensör');
      return arrive ? 'gelen' : 'giden';
    }
    if (sensor == 'a') {
      _aAt = now;
    } else {
      _bAt = now;
    }
    return 'bekleniyor';
  }

  // ---------- Selam ----------

  /// [mode]: auto (saat aralığına göre), arrive, depart, generic.
  Future<bool> trigger(String mode, {String source = ''}) async {
    final now = DateTime.now();
    if (_robot.isSleeping) return false;
    if (now.difference(_lastGreet).inSeconds < _cfg.cooldownSeconds) return false;
    if (_cfg.pauseWhileTalking) {
      final busy = _voice.state == VoiceState.speaking ||
          _voice.state == VoiceState.thinking ||
          _robot.announcing ||
          _music.isPlaying ||
          _robot.gameBadge.isNotEmpty ||
          now.difference(_robot.lastInteraction).inSeconds < 8;
      if (busy) return false;
    }
    final m = mode == 'auto' ? _cfg.modeAt(now) : mode;
    final phrases = _cfg.phrasesFor(m);
    if (phrases.isEmpty) return false;
    _lastGreet = now;
    final day = '${now.year}-${now.month}-${now.day}';
    if (_greetedDay != day) {
      _greetedDay = day;
      greetedToday = 0;
    }
    greetedToday++;
    lastEvent = '${source.isEmpty ? '' : '$source: '}${m == 'arrive' ? 'gelen' : m == 'depart' ? 'giden' : 'biri'} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    stats?.event(m == 'arrive' ? 'arrive' : m == 'depart' ? 'depart' : 'visitor');
    notifyListeners();
    final text = _profiles.pick(phrases);
    final emotion = m == 'depart' ? Emotion.wink : Emotion.happy;
    if (greetHook != null) {
      await greetHook!(text, emotion);
    } else {
      await _voice.speak(_profiles.fill(text));
    }
    return true;
  }

  @override
  void dispose() {
    _disposeController();
    _detector?.close();
    super.dispose();
  }
}
