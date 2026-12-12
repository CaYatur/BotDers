import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:path_provider/path_provider.dart';
import 'model_service.dart';
import 'audio_prep.dart';
import 'sherpa_worker.dart';
import 'wav_encoder.dart';

/// idle: boşta, listening: dinliyor, thinking: duyduğunu yazıya çeviriyor, speaking: konuşuyor
enum VoiceState { idle, listening, thinking, speaking }

class VoiceService extends ChangeNotifier {
  final ModelService _modelService;

  VoiceService(this._modelService);

  VoiceState _state = VoiceState.idle;
  VoiceState get state => _state;

  String _lastRecognizedText = '';
  String get lastRecognizedText => _lastRecognizedText;

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  bool _useSherpa = false;
  bool get useSherpa => _useSherpa;

  bool get canListen => _sttWorker?.hasStt == true || _sherpaRecognizer != null;
  bool get canSpeak => _ttsWorker?.hasTts == true || _sherpaTts != null;

  // Sürekli dinleme: konuşma bitince kendiliğinden tekrar dinler.
  bool _autoListen = true;
  bool get autoListen => _autoListen;
  set autoListen(bool value) {
    if (_autoListen == value) return;
    _autoListen = value;
    notifyListeners();
    if (value) _scheduleAutoListen();
  }

  // Konuşma hızı: 0.5 (yavaş) - 2.0 (hızlı)
  double _ttsSpeed = 0.9;
  double get ttsSpeed => _ttsSpeed;
  set ttsSpeed(double value) {
    _ttsSpeed = value.clamp(0.5, 2.0);
    notifyListeners();
  }

  /// Konuşma sesi düzeyi (0..1)
  double _speechVolume = 1.0;
  double get speechVolume => _speechVolume;
  set speechVolume(double v) {
    _speechVolume = v.clamp(0.0, 1.0);
    _audioPlayer.setVolume(_speechVolume);
  }

  /// Bu desibelin üstü konuşma sayılır. Gürültülü ortamda yükseltin (ör. -25).
  /// [adaptiveThreshold] açıksa yalnızca ilk değer olarak kullanılır.
  double speechThresholdDb = -30.0;

  /// Eşiği ortam gürültüsüne göre kendiliğinden ayarla.
  bool adaptiveThreshold = true;

  /// Konuşma bitti sayılması için gereken sessizlik.
  int silenceMs = 1500;

  /// Tek seferde en uzun dinleme (saniye).
  int maxListenSec = 20;

  /// Cihazın gürültü azaltmasını kullan.
  bool noiseSuppress = false;

  /// Konuşma sesinin perdesi (1.0 = modelin kendi sesi).
  double voicePitch = 1.0;

  /// Ortam gürültüsünün tahmini düzeyi (dBFS).
  double _noiseFloorDb = -48;
  double get noiseFloorDb => _noiseFloorDb;

  /// Şu an kullanılan konuşma eşiği (dBFS).
  double get effectiveThresholdDb => adaptiveThreshold
      ? (_noiseFloorDb + 10).clamp(-52.0, -18.0).toDouble()
      : speechThresholdDb;

  /// Şu an dinlerken biri konuşuyor mu?
  bool get isHearingSpeech => _state == VoiceState.listening && _speechDetected;

  /// Konuşma duyuldu ama ne dendiği çıkarılamadı (ör. "Bir daha söyler misin?" demek için).
  void Function()? onUnclear;

  /// Dinlemeyi geçici olarak durdurma sayacı (müzik çalarken, duyuru yaparken, uyku modunda).
  int _suspendCount = 0;
  bool get isSuspended => _suspendCount > 0;

  void suspendListening() {
    _suspendCount++;
    if (_state == VoiceState.listening) cancelListening();
  }

  void resumeListening() {
    if (_suspendCount > 0) _suspendCount--;
    if (_suspendCount == 0) _scheduleAutoListen();
  }

  Function(String)? onResult;
  Function(String)? onPartialResult;

  SherpaWorker? _ttsWorker;
  SherpaWorker? _sttWorker;
  bool _restartingTts = false;
  bool _restartingStt = false;
  DateTime _lastTtsRestart = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSttRestart = DateTime.fromMillisecondsSinceEpoch(0);
  sherpa.OfflineTts? _sherpaTts;
  sherpa.OfflineRecognizer? _sherpaRecognizer;
  AudioPlayer _audioPlayer = AudioPlayer();
  StreamSubscription<void>? _completeSub;
  String? _lastWavPath;
  final AudioRecorder _recorder = AudioRecorder();
  String _tempDir = '';
  Timer? _recordingTimer;
  Timer? _silenceTimer;
  Timer? _amplitudePoller;
  bool _speechDetected = false;
  int _voicedMs = 0;
  double _peakDb = -160;
  Completer<void>? _speakCompleter;
  int _ttsCounter = 0;

  // Dudak senkronu: konuşma sesinin 20 ms'lik dilimlerdeki şiddeti (0..1)
  Float32List _mouthEnvelope = Float32List(0);
  DateTime? _playStart;
  static const int _envelopeMs = 20;

  // Anlık mikrofon seviyesi (0..1), dinlerken yüzde göstermek için
  double _micLevel = 0;
  double get micLevel => _micLevel;

  /// Mikrofonun son ölçülen ses seviyesi (dBFS) ve zamanı. Gürültü uyarısı için.
  double lastDb = -160;
  DateTime lastDbAt = DateTime.fromMillisecondsSinceEpoch(0);

  static const int _pollMs = 100;
  static const int _minVoicedMs = 200;
  static const int _minRecognizedTextLength = 2;

  /// Konuşurken ağzın ne kadar açık olacağı (0..1).
  double get mouthLevel {
    if (_state != VoiceState.speaking || _playStart == null || _mouthEnvelope.isEmpty) return 0;
    final idx = DateTime.now().difference(_playStart!).inMilliseconds ~/ _envelopeMs;
    if (idx < 0 || idx >= _mouthEnvelope.length) return 0;
    return _mouthEnvelope[idx];
  }

  Future<void> init() async {
    if (_isInitialized) return;

    final tempDir = await getTemporaryDirectory();
    _tempDir = tempDir.path;

    if (_modelService.areModelsReady) {
      await _initSherpa();
    }

    await _setupPlayer();

    _isInitialized = true;
    notifyListeners();
  }

  /// Konuşma oynatıcısını hazırlar. Ses odağı istemez: başka bir ses (şarkı, mikrofon)
  /// odağı tutuyor olsa bile robotun sesi susturulmaz.
  Future<void> _setupPlayer() async {
    await _completeSub?.cancel();
    _completeSub = _audioPlayer.onPlayerComplete.listen((_) => _finishSpeaking());
    try {
      await _audioPlayer.setReleaseMode(ReleaseMode.stop);
      await _audioPlayer.setAudioContext(
          AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    } catch (e) {
      debugPrint('Ses oynatıcı ayarı: $e');
    }
  }

  /// Oynatıcı bozulduysa yenisini kurar.
  Future<void> _recreatePlayer() async {
    debugPrint('Konuşma oynatıcısı yeniden kuruluyor');
    final old = _audioPlayer;
    await _completeSub?.cancel();
    _completeSub = null;
    _audioPlayer = AudioPlayer();
    try {
      await old.dispose();
    } catch (_) {}
    await _setupPlayer();
  }

  void _finishSpeaking() {
    if (_state == VoiceState.speaking) {
      _state = VoiceState.idle;
      _playStart = null;
      notifyListeners();
    }
    final c = _speakCompleter;
    _speakCompleter = null;
    if (c != null && !c.isCompleted) c.complete();
    _scheduleAutoListen();
  }

  /// Sürekli dinleme açıksa dinlemeye geri döner (sonuç işlenmeden geçildiğinde çağrılır).
  void resumeAutoListen() => _scheduleAutoListen(delayMs: 250);

  void _scheduleAutoListen({int delayMs = 350}) {
    if (!_autoListen || !canListen || isSuspended) return;
    Future.delayed(Duration(milliseconds: delayMs), () {
      if (_state == VoiceState.idle && _autoListen && !isSuspended && _speakCompleter == null) {
        startListening();
      }
    });
  }

  SherpaPaths _paths() {
    final sttModel = _modelService.activeSttModel;
    final sttDir = _modelService.sttModelDir;
    final sep = Platform.pathSeparator;
    return SherpaPaths(
      withTts: _modelService.isTtsModelReady,
      ttsModel: _modelService.ttsModelFile,
      ttsTokens: _modelService.ttsTokensFile,
      espeakDir: _modelService.espeakDataDir,
      lengthScale: _modelService.isRoboticVoice ? 1.8 : 1.0,
      ttsEngine: _modelService.activeTtsModel.engine,
      ttsVoices: _modelService.ttsVoicesFile,
      ttsSid: _modelService.activeTtsModel.speakerId,
      withStt: _modelService.isSttModelReady,
      sttEncoder: '$sttDir$sep${sttModel.encoderFile}',
      sttDecoder: '$sttDir$sep${sttModel.decoderFile}',
      sttTokens: '$sttDir$sep${sttModel.tokensFile}',
      sttThreads: sttThreadCount(),
    );
  }

  Future<void> _initSherpa() async {
    final paths = _paths();

    // Ana iş parçacığında da yerel kütüphaneyi hazırla; yoksa sherpa'nın yardımcı işlevleri
    // ("Please initialize sherpa-onnx first") hata verir.
    try {
      sherpa.initBindings();
    } catch (e) {
      debugPrint('sherpa_onnx bindings init (may already be done): $e');
    }

    // Önce modelleri arka plandaki işçilerde açmayı dene (yüz animasyonu donmasın diye).
    // Konuşma ve dinleme ayrı işçilerde: uzun bir ses tanıma konuşmayı bekletmez.
    if (!kIsWeb) {
      final results = await Future.wait([
        paths.withTts ? SherpaWorker.start(paths, role: 'tts') : Future<SherpaWorker?>.value(null),
        paths.withStt ? SherpaWorker.start(paths, role: 'stt') : Future<SherpaWorker?>.value(null),
      ]);
      _ttsWorker = results[0];
      _sttWorker = results[1];
      debugPrint('Sherpa işçileri (TTS: ${_ttsWorker?.hasTts}, STT: ${_sttWorker?.hasStt})');
    }

    // İşçi açılamadıysa eski yöntem: ana iş parçacığında.
    if (paths.withTts && _ttsWorker?.hasTts != true) {
      try {
        _sherpaTts = paths.createTts();
      } catch (e) {
        debugPrint('Sherpa TTS init error: $e');
        _sherpaTts = null;
      }
    }
    if (paths.withStt && _sttWorker?.hasStt != true) {
      try {
        _sherpaRecognizer = paths.createRecognizer();
      } catch (e) {
        debugPrint('Sherpa STT init error: $e');
        _sherpaRecognizer = null;
      }
    }
    _useSherpa = canSpeak || canListen;
    debugPrint('Using sherpa_onnx: $_useSherpa (TTS: $canSpeak, STT: $canListen)');
  }

  /// Ses tanımada kullanılacak çekirdek sayısı: cihazın yarısı kadar, 2 ile 4 arası.
  static int sttThreadCount() {
    try {
      return (Platform.numberOfProcessors ~/ 2).clamp(2, 4);
    } catch (_) {
      return 2;
    }
  }

  /// Konuşma işçisi çöktü ya da takıldıysa yeniden başlatır.
  Future<bool> _restartTtsWorker() async {
    if (_restartingTts || kIsWeb) return false;
    if (DateTime.now().difference(_lastTtsRestart) < const Duration(seconds: 5)) return false;
    _restartingTts = true;
    _lastTtsRestart = DateTime.now();
    try {
      debugPrint('Konuşma işçisi yeniden başlatılıyor');
      _ttsWorker?.dispose();
      _ttsWorker = null;
      final paths = _paths();
      if (!paths.withTts) return false;
      _ttsWorker = await SherpaWorker.start(paths, role: 'tts');
      if (_ttsWorker == null && _sherpaTts == null) {
        try {
          _sherpaTts = paths.createTts();
        } catch (e) {
          debugPrint('Sherpa TTS init error: $e');
        }
      }
      return canSpeak;
    } finally {
      _restartingTts = false;
    }
  }

  /// Dinleme işçisi çöktü ya da takıldıysa yeniden başlatır.
  Future<bool> _restartSttWorker() async {
    if (_restartingStt || kIsWeb) return false;
    if (DateTime.now().difference(_lastSttRestart) < const Duration(seconds: 5)) return false;
    _restartingStt = true;
    _lastSttRestart = DateTime.now();
    try {
      debugPrint('Dinleme işçisi yeniden başlatılıyor');
      _sttWorker?.dispose();
      _sttWorker = null;
      final paths = _paths();
      if (!paths.withStt) return false;
      _sttWorker = await SherpaWorker.start(paths, role: 'stt');
      return canListen;
    } finally {
      _restartingStt = false;
    }
  }

  Future<void> reinitialize() async {
    _isInitialized = false;
    _useSherpa = false;
    _ttsWorker?.dispose();
    _ttsWorker = null;
    _sttWorker?.dispose();
    _sttWorker = null;
    _sherpaTts?.free();
    _sherpaTts = null;
    _sherpaRecognizer?.free();
    _sherpaRecognizer = null;
    await init();
  }

  Future<void> startListening({bool force = false}) async {
    if (isSuspended && !force) return;
    if (_state == VoiceState.listening || _state == VoiceState.thinking) return;
    if (_state == VoiceState.speaking) {
      await stopSpeaking();
    }

    if (!canListen) {
      debugPrint('STT not available - models not downloaded');
      return;
    }

    _state = VoiceState.listening;
    _lastRecognizedText = '';
    _speechDetected = false;
    notifyListeners();
    await _startRecording();
  }

  Future<void> _startRecording() async {
    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        debugPrint('Microphone permission denied');
        _state = VoiceState.idle;
        notifyListeners();
        return;
      }

      final recordPath = '$_tempDir${Platform.pathSeparator}stt_recording.wav';

      await _recorder.start(
        RecordConfig(
          encoder: AudioEncoder.wav,
          numChannels: 1,
          sampleRate: 16000,
          bitRate: 256000,
          autoGain: true,
          noiseSuppress: noiseSuppress,
          // Robot konuşurken dinlemediği için yankı gidermeye gerek yok; bazı tabletlerde
          // yankı giderme ses yolunu "telefon görüşmesi" kipine alıp hoparlörü kısıyor.
          echoCancel: false,
          androidConfig: const AndroidRecordConfig(
            audioSource: AndroidAudioSource.voiceRecognition,
            manageBluetooth: false,
          ),
        ),
        path: recordPath,
      );

      _speechDetected = false;
      _voicedMs = 0;
      _peakDb = -160;
      _amplitudePoller?.cancel();
      _amplitudePoller = Timer.periodic(const Duration(milliseconds: _pollMs), (_) async {
        try {
          final amp = await _recorder.getAmplitude();
          final db = amp.current;
          if (!db.isFinite) return;
          lastDb = db;
          lastDbAt = DateTime.now();
          _micLevel = ((db + 50) / 40).clamp(0.0, 1.0);
          final thr = effectiveThresholdDb;

          if (db > thr) {
            if (!_speechDetected) {
              _speechDetected = true;
              debugPrint('Speech detected (${db.toStringAsFixed(1)} dB, eşik ${thr.toStringAsFixed(1)})');
            }
            _voicedMs += _pollMs;
            if (db > _peakDb) _peakDb = db;
            _silenceTimer?.cancel();
            _silenceTimer = null;
          } else {
            // Konuşma yokken ortam gürültüsünü izle: düşüşe hızlı, yükselişe yavaş uy.
            _noiseFloorDb = db < _noiseFloorDb
                ? _noiseFloorDb * 0.7 + db * 0.3
                : _noiseFloorDb + (db - _noiseFloorDb) * 0.03;
            _noiseFloorDb = _noiseFloorDb.clamp(-70.0, -25.0);
            if (_speechDetected && _silenceTimer == null) {
              _silenceTimer = Timer(Duration(milliseconds: silenceMs), () {
                stopListening();
              });
            }
          }
        } catch (_) {}
      });

      _recordingTimer?.cancel();
      _recordingTimer = Timer(Duration(seconds: maxListenSec), () {
        if (_speechDetected) {
          stopListening();
        } else {
          // Hiç konuşma yoksa sessizce baştan başla (uzun kayıtları önler).
          _restartRecording();
        }
      });
    } catch (e) {
      debugPrint('Recording start error: $e');
      _state = VoiceState.idle;
      notifyListeners();
    }
  }

  Future<void> _restartRecording() async {
    _amplitudePoller?.cancel();
    _silenceTimer?.cancel();
    try {
      if (await _recorder.isRecording()) await _recorder.stop();
    } catch (_) {}
    if (_state == VoiceState.listening && !isSuspended) {
      await _startRecording();
    }
  }

  void _stopTimers() {
    _recordingTimer?.cancel();
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _amplitudePoller?.cancel();
    _micLevel = 0;
  }

  /// Dinlemeyi bırakır ve kaydı çöpe atar (sonuç üretmez).
  Future<void> cancelListening() async {
    _stopTimers();
    try {
      if (await _recorder.isRecording()) await _recorder.stop();
    } catch (_) {}
    if (_state == VoiceState.listening) {
      _state = VoiceState.idle;
      notifyListeners();
    }
  }

  /// Dinlemeyi bitirir ve kaydedileni yazıya çevirir.
  Future<void> stopListening() async {
    _stopTimers();
    try {
      if (await _recorder.isRecording()) {
        final path = await _recorder.stop();
        if (path != null && path.isNotEmpty && _state == VoiceState.listening) {
          await _processRecording(path);
          return;
        }
      }
    } catch (e) {
      debugPrint('Stop recording error: $e');
    }

    if (_state == VoiceState.listening) {
      _state = VoiceState.idle;
      notifyListeners();
    }
  }

  Future<String?> _recognize(Float32List samples) async {
    if (_sttWorker?.hasStt == true) {
      final r = await _sttWorker!.stt(samples, 16000);
      if (r == null && _sttWorker?.alive != true) {
        // İşçi çöktü ya da takıldı: yenisini aç ve bir kez daha dene.
        if (await _restartSttWorker() && _sttWorker != null) return _sttWorker!.stt(samples, 16000);
      }
      return r;
    }
    if (_sherpaRecognizer == null) return null;
    final stream = _sherpaRecognizer!.createStream();
    stream.acceptWaveform(samples: samples, sampleRate: 16000);
    _sherpaRecognizer!.decode(stream);
    final result = _sherpaRecognizer!.getResult(stream);
    stream.free();
    return result.text;
  }

  Future<void> _processRecording(String wavPath) async {
    final voicedMs = _voicedMs;
    final hasEnoughSpeech = _speechDetected && voicedMs >= _minVoicedMs;
    final file = File(wavPath);
    try {
      if (!hasEnoughSpeech || !file.existsSync()) {
        _state = VoiceState.idle;
        notifyListeners();
        _scheduleAutoListen(delayMs: 300);
        return;
      }

      _state = VoiceState.thinking;
      notifyListeners();

      final bytes = await file.readAsBytes();
      final raw = _readWavSamples(bytes);
      final samples = raw == null || raw.isEmpty ? raw : AudioPrep.prepare(raw, 16000);
      if (samples == null || samples.isEmpty) {
        _state = VoiceState.idle;
        notifyListeners();
        _scheduleAutoListen(delayMs: 300);
        return;
      }

      final text = _cleanWhisperText((await _recognize(samples)) ?? '');
      debugPrint('STT result: "$text"');

      if (_state != VoiceState.thinking) return; // bu arada başka bir şey (duyuru vb.) başladı

      _state = VoiceState.idle;
      if (text.length >= _minRecognizedTextLength) {
        _lastRecognizedText = text;
        notifyListeners();
        onResult?.call(text);
      } else if (voicedMs >= 600 && onUnclear != null) {
        // Belirgin bir konuşma vardı ama anlaşılamadı: cevapsız bırakma.
        notifyListeners();
        onUnclear!.call();
      } else {
        notifyListeners();
        _scheduleAutoListen(delayMs: 300);
      }
    } catch (e) {
      debugPrint('Process recording error: $e');
      _state = VoiceState.idle;
      notifyListeners();
      _scheduleAutoListen(delayMs: 800);
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  /// Whisper sessizlikte bazen "Altyazı M.K." gibi uydurma metinler üretir; bunları ayıklar.
  String _cleanWhisperText(String t) {
    var text = t.trim();
    if (text.isEmpty) return '';
    final lower = text.toLowerCase();
    const hallucinations = [
      'altyazı', 'abone ol', 'izlediğiniz için', 'm.k.', 'www.', 'http', '♪',
    ];
    for (final h in hallucinations) {
      if (lower.startsWith(h)) return '';
    }
    // "(Müzik)", "[Alkış]" gibi parantez içi açıklamaları sil; geri kalan konuşmayı koru.
    text = text.replaceAll(RegExp(r'[\(\[][^\)\]]*[\)\]]'), ' ').replaceAll('♪', ' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return '';
    text = text.replaceAll(RegExp(r'^[.,!?;:\s]+|[.,!?;:\s]+$'), '');
    return text;
  }

  Float32List? _readWavSamples(Uint8List bytes) {
    if (bytes.length < 44) return null;

    int dataOffset = 12;
    while (dataOffset < bytes.length - 8) {
      final chunkId = String.fromCharCodes(bytes.sublist(dataOffset, dataOffset + 4));
      final chunkSize = bytes[dataOffset + 4] |
          (bytes[dataOffset + 5] << 8) |
          (bytes[dataOffset + 6] << 16) |
          (bytes[dataOffset + 7] << 24);

      if (chunkId == 'data') {
        dataOffset += 8;
        final numSamples = chunkSize ~/ 2;
        final samples = Float32List(numSamples);
        for (int i = 0; i < numSamples && (dataOffset + i * 2 + 1) < bytes.length; i++) {
          final low = bytes[dataOffset + i * 2];
          final high = bytes[dataOffset + i * 2 + 1];
          int sample = low | (high << 8);
          if (sample >= 32768) sample -= 65536;
          samples[i] = sample / 32768.0;
        }
        return samples;
      }

      dataOffset += 8 + chunkSize;
      if (chunkSize % 2 != 0) dataOffset++;
    }

    return null;
  }

  Future<TtsAudio?> _synthesize(String text, double speed) async {
    if (_ttsWorker?.hasTts == true) {
      final r = await _ttsWorker!.tts(text, speed);
      if (r != null) return r;
      if (_ttsWorker?.alive != true) {
        // Konuşma işçisi çöktü ya da takıldı: yenisini aç ve bir kez daha dene.
        if (await _restartTtsWorker()) return _synthesize(text, speed);
      }
      return null;
    }
    if (_sherpaTts == null) return null;
    try {
      final audio = _sherpaTts!.generate(text: text, sid: _modelService.activeTtsModel.speakerId, speed: speed);
      return TtsAudio(audio.samples, audio.sampleRate);
    } catch (e) {
      debugPrint('TTS error: $e');
      return null;
    }
  }

  /// Metni seslendirir. Dönen Future, konuşma BİTİNCE tamamlanır.
  Future<void> speak(String text) async {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;

    if (_state == VoiceState.listening || _state == VoiceState.thinking) {
      await cancelListening();
      _state = VoiceState.idle;
    }
    if (_state == VoiceState.speaking) {
      await stopSpeaking();
    }

    if (!canSpeak) {
      debugPrint('TTS not available - models not downloaded');
      return;
    }

    final myTurn = ++_ttsCounter;
    final completer = Completer<void>();
    _speakCompleter = completer;
    _state = VoiceState.speaking;
    _playStart = null;
    notifyListeners();

    try {
      final pitch = voicePitch.clamp(0.8, 1.3).toDouble();
      final audio = await _synthesize(clean, _ttsSpeed / pitch);
      if (myTurn != _ttsCounter) return; // bu arada başka konuşma başladı
      if (audio == null || audio.samples.isEmpty) {
        debugPrint('Konuşma sesi üretilemedi; yalnızca yazı gösterildi.');
        _finishSpeaking();
        return completer.future;
      }

      Float32List samples = AudioPrep.shiftPitch(audio.samples, pitch);
      if (_modelService.isRoboticVoice) {
        samples = _applyRoboticEffect(samples, audio.sampleRate);
      }
      _mouthEnvelope = _buildEnvelope(samples, audio.sampleRate);

      // Her konuşma kendi dosyasına yazılır: aynı dosyanın üzerine yazmak bazı tabletlerde
      // oynatıcının eski sesi çalmasına ya da hiç çalmamasına yol açıyor.
      final wavPath = '$_tempDir${Platform.pathSeparator}tts_$myTurn.wav';
      // Ses arka plandaki işçide üretilir; ana iş parçacığında sherpa başlatılmamış olabilir.
      // Bu yüzden WAV dosyasını yerel kütüphaneye gerek duymadan yazıyoruz.
      await File(wavPath).writeAsBytes(encodeWav(samples, audio.sampleRate), flush: true);
      final previous = _lastWavPath;
      _lastWavPath = wavPath;
      if (previous != null) {
        File(previous).delete().catchError((_) => File(previous));
      }

      final durationMs = samples.length * 1000 ~/ audio.sampleRate;
      await _playFile(wavPath, myTurn, durationMs);
      if (myTurn != _ttsCounter) return completer.future;
      _playStart = DateTime.now();
      notifyListeners();

      // Güvenlik: oynatıcı bitiş olayını kaçırırsa da takılmayalım.
      Future.delayed(Duration(milliseconds: durationMs + 1500), () {
        if (myTurn == _ttsCounter && _state == VoiceState.speaking) _finishSpeaking();
      });
    } catch (e, stack) {
      debugPrint('Speak error: $e\n$stack');
      _finishSpeaking();
    }
    return completer.future;
  }

  /// Dosyayı çalar; oynatıcı sesi başlatamazsa yenisini kurup bir kez daha dener.
  Future<void> _playFile(String path, int myTurn, int durationMs) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await _audioPlayer.setVolume(_speechVolume);
        await _audioPlayer.play(DeviceFileSource(path)).timeout(const Duration(seconds: 4));
        if (durationMs < 900) return;
        await Future.delayed(const Duration(milliseconds: 450));
        if (myTurn != _ttsCounter) return;
        final st = _audioPlayer.state;
        if (st == PlayerState.playing || st == PlayerState.completed) return;
        debugPrint('Konuşma sesi başlamadı (durum: $st)');
      } catch (e) {
        debugPrint('Konuşma sesi çalınamadı: $e');
      }
      if (myTurn != _ttsCounter) return;
      await _recreatePlayer();
    }
  }

  /// Konuşma sesinden ağız hareketi için şiddet zarfı çıkarır.
  Float32List _buildEnvelope(Float32List samples, int sampleRate) {
    final frame = math.max(1, sampleRate * _envelopeMs ~/ 1000);
    final n = (samples.length / frame).ceil();
    final env = Float32List(n);
    double maxRms = 0.0001;
    for (var i = 0; i < n; i++) {
      double sum = 0;
      final start = i * frame;
      final end = math.min(samples.length, start + frame);
      for (var j = start; j < end; j++) {
        sum += samples[j] * samples[j];
      }
      final rms = math.sqrt(sum / math.max(1, end - start));
      env[i] = rms;
      if (rms > maxRms) maxRms = rms;
    }
    for (var i = 0; i < n; i++) {
      // biraz yumuşat ve 0..1'e ölçekle
      final v = (env[i] / maxRms);
      env[i] = math.pow(v, 0.7).toDouble().clamp(0.0, 1.0);
    }
    return env;
  }

  /// Apply robotic audio effect: ring modulation + bit crushing
  Float32List _applyRoboticEffect(Float32List input, int sampleRate) {
    final output = Float32List(input.length);
    const ringFreq = 50.0; // Ring modulation frequency in Hz
    const bitDepth = 12; // Bit crush depth (lower = more robotic)
    final levels = (1 << bitDepth).toDouble();

    for (int i = 0; i < input.length; i++) {
      // Ring modulation: multiply by a sine wave to add metallic quality
      final ringMod = math.sin(2.0 * math.pi * ringFreq * i / sampleRate);
      double sample = input[i] * (0.6 + 0.4 * ringMod);

      // Bit crushing: reduce bit depth for digital/electronic sound
      sample = (sample * levels).roundToDouble() / levels;

      // Slight overdrive/clipping for extra edge
      sample = (sample * 1.3).clamp(-1.0, 1.0);

      output[i] = sample;
    }
    return output;
  }

  Future<void> stopSpeaking() async {
    _ttsCounter++;
    try {
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint('Stop speaking error: $e');
    }
    _state = VoiceState.idle;
    _playStart = null;
    final c = _speakCompleter;
    _speakCompleter = null;
    if (c != null && !c.isCompleted) c.complete();
    notifyListeners();
  }

  @override
  void dispose() {
    _stopTimers();
    _recorder.dispose();
    _completeSub?.cancel();
    _audioPlayer.dispose();
    _ttsWorker?.dispose();
    _sttWorker?.dispose();
    _sherpaTts?.free();
    _sherpaRecognizer?.free();
    super.dispose();
  }
}
