import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'model_service.dart';
import 'vad_worker.dart';
import 'audio_prep.dart';
import 'echo_gate.dart';
import 'heard_log.dart';
import 'mic_capture.dart';
import 'system_stt.dart';
import 'sherpa_worker.dart';
import 'wav_encoder.dart';
import 'text_matcher.dart';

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

  bool get canListen {
    switch (engineChoice.engine) {
      case SttEngines.system:
        return sysInfo.available;
      default:
        return _sttWorker?.hasStt == true || _sherpaRecognizer != null;
    }
  }

  // ---- Ses tanıma motoru ----
  final SystemStt _sys = SystemStt();

  /// Android ses tanıma hizmetinin durumu (açılışta okunur).
  SystemSttInfo sysInfo = const SystemSttInfo(available: false);

  /// Ayarlardaki motor seçimi (cihaza özel): otomatik, whisper, system, seda.
  String sttEngineSetting = SttEngines.auto;

  /// Whisper bu cihazda hız testinde yavaş kaldı (otomatikte hafif motora geçilir).
  bool whisperSlow = false;

  /// Android ses tanımada çevrimdışı tanıma tercih edilsin (dil paketi indirilmişse).
  bool sysPreferOffline = false;

  /// Android ses tanımanın bip sesini kıs.
  bool sysMuteBeep = true;

  /// Seçilen motor ve nedeni.
  SttEngineChoice engineChoice = const SttEngineChoice(SttEngines.whisper, '');
  String get activeEngine => engineChoice.engine;
  bool get usingSystemStt => activeEngine == SttEngines.system;

  /// Motor değişti (ör. internet yok diye) bilgisi: ayarlarda ve son duyulanlarda gösterilir.
  String engineNote = '';

  /// Tanıyıcının seçeneklerinden birini seçer (ad, sayı vb. bekleniyorsa onu içereni).
  String Function(List<String> alternatives)? pickAlternative;

  bool _sysActive = false;
  DateTime? _sysStartAt;
  int _sysQuickQuiet = 0;
  String? _forcedEngine;
  String _forcedReason = '';
  bool _sysReady = false;
  int _sysErrors = 0;
  int _sysNetErrors = 0;
  Timer? _sysWatchdog;
  DateTime? _sysEndAt;

  /// Mikrofonun tanı bilgisi (yönetim ekranında gösterilir).
  final MicDiag micDiag = MicDiag();
  int _micCfgIndex = 0;
  int get micConfigIndex => _micCfgIndex;
  set micConfigIndex(int i) => _micCfgIndex = i < 0 ? 0 : i;

  /// Çalışan mikrofon ayarı değişti (cihaza kaydedilsin diye).
  void Function(int index)? onMicConfigChanged;
  List<MicConfig> get micConfigs => MicConfig.fallbacks(micSource, micAutoGain);
  MicConfig get micConfig {
    final list = micConfigs;
    return list[_micCfgIndex.clamp(0, list.length - 1)];
  }

  Resampler16k? _resampler;
  DateTime? _streamStartAt;
  Timer? _captureTimer;
  Timer? _captureRetry;
  bool _captureOk = false;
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

  /// Android mikrofon kaynağı (cihaza özel ayar). Varsayılan, ses tanıma için ayarlanmış yoldur.
  String _micSource = 'voiceRecognition';
  String get micSource => _micSource;
  set micSource(String v) {
    if (v == _micSource) return;
    _micSource = v;
    _micCfgIndex = 0;
    _captureOk = false;
  }

  /// Telefonun kendi otomatik ses yükseltmesi.
  bool _micAutoGain = true;
  bool get micAutoGain => _micAutoGain;
  set micAutoGain(bool v) {
    if (v == _micAutoGain) return;
    _micAutoGain = v;
    _micCfgIndex = 0;
    _captureOk = false;
  }

  static const micSources = ['voiceRecognition', 'mic', 'voiceCommunication', 'camcorder', 'unprocessed'];

  static AndroidAudioSource androidSource(String id) => switch (id) {
        'mic' => AndroidAudioSource.mic,
        'voiceCommunication' => AndroidAudioSource.voiceCommunication,
        'camcorder' => AndroidAudioSource.camcorder,
        'unprocessed' => AndroidAudioSource.unprocessed,
        _ => AndroidAudioSource.voiceRecognition,
      };

  /// Akıllı dinleme: konuşmayı gürültüden Silero VAD ile ayırır, ses tanımaya yalnızca
  /// konuşulan kısmı gönderir. Kapalıysa ya da algılayıcı açılamazsa ses düzeyine bakılır.
  bool useVad = true;

  /// Robot cümlesini bitirmek üzereyken mikrofonu açar (yalnızca akıllı dinlemede).
  /// Konuşma bitince dinlemeye beklemeden geçilir; robotun son anlarında başlayan söz kaçmaz.
  bool earlyListen = false;

  /// Mikrofon robot konuşurken önceden açıldı mı (ses tutuluyor ama henüz dinlenmiyor).
  bool _earlyArmed = false;
  Timer? _earlyTimer;

  /// Konuşma bitince dinlemeye geçerken (araya giren konuşma yoksa) son ne kadar ses tutulsun.
  static const int _earlyKeepSamples = 16000 * 6 ~/ 10;

  /// Robot konuşurken en fazla ne kadar ses tutulur.
  static const int _earlyMaxSamples = 16000 * 10;

  /// Robot konuşurken gelen ses parçaları: ses, araya giren konuşma mı, robotun o anki sesi.
  final List<({Float32List data, bool speech, double env})> _armChunks = [];
  int _armSamples = 0; // tutulan toplam örnek
  int _armTotal = 0; // açıldığından beri gelen örnek
  int _armDropped = 0; // baştan atılan örnek
  DateTime? _armAt;
  final EchoGate _echo = EchoGate();

  /// Araya giren konuşma algılandı mı (tanı ve sınama için).
  bool get bargeInHeard => _echo.speechStart != null;

  /// Konuşma başladıktan sonra en uzun dinleme (saniye). Gürültülü sınıfta konuşma bitmiş
  /// sayılmasa bile bu süre dolunca duyulan kısım tanımaya gönderilir.
  int maxUtteranceSec = 12;

  /// Son ses tanımanın süresi (ms) ve hangi modelle yapıldığı (tanı bilgisi için).
  int? lastSttMs;
  String lastSttModel = '';
  int lastSttAudioMs = 0;

  /// Akıllı dinleme şu an çalışıyor mu?
  bool get vadActive => useVad && _vad?.alive == true;
  bool get vadAvailable => _vad?.alive == true;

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
    if (_earlyArmed) _disarmEarly();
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
  TtsEngine? _sherpaTts;
  SttDecoder? _sherpaRecognizer;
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

  // Akıllı dinleme (VAD) ile akış kaydı
  VadWorker? _vad;
  StreamSubscription<Uint8List>? _streamSub;
  bool _streamMode = false;
  final List<Float32List> _chunks = [];
  int _bufOffset = 0; // _chunks[0]'ın kayıttaki yeri (örnek)
  int _bufLen = 0;
  int? _carryByte;
  final List<SpeechSpan> _spans = [];
  Timer? _utteranceTimer;
  bool _vadSpeaking = false;
  bool _finishing = false;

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

  /// Yazıya dökülen metin cevap için yeterli mi? Tek haneli sayılar ("4", "9") da sayılır:
  /// oyunlarda çocuk yalnızca sayıyı söyler.
  static bool usableText(String text) =>
      text.length >= _minRecognizedTextLength || RegExp(r'^\d+$').hasMatch(text);

  /// Robot konuşmaya başladığı için hemen iletilemeyen duyulan cümle; konuşma bitince iletilir.
  String? _deferredResult;

  /// Konuşurken ağzın ne kadar açık olacağı (0..1).
  double get mouthLevel {
    if (_state != VoiceState.speaking || _playStart == null || _mouthEnvelope.isEmpty) return 0;
    final idx = DateTime.now().difference(_playStart!).inMilliseconds ~/ _envelopeMs;
    if (idx < 0 || idx >= _mouthEnvelope.length) return 0;
    return _mouthEnvelope[idx];
  }

  /// Modeller arka planda açılırken tamamlanacak iş (açılış ekranı beklemesin diye).
  Future<void>? _sherpaLoading;

  /// Ses modelleri şu an açılıyor mu (ekranda bilgi göstermek için).
  bool get isLoadingModels => _sherpaLoading != null;

  /// Ses modellerinin açılması bitince tamamlanır.
  Future<void> get modelsReady => _sherpaLoading ?? Future<void>.value();

  /// [waitForModels] false ise ses modelleri arka planda açılır; uygulama ekranı hemen gelir.
  Future<void> init({bool waitForModels = true}) async {
    if (_isInitialized) return;

    final tempDir = await getTemporaryDirectory();
    _tempDir = tempDir.path;

    if (SystemStt.supported) {
      sysInfo = await _sys.info();
      _sys.onEvent = _onSysEvent;
      _sys.listen();
    }
    decideEngine();

    if (_modelService.isTtsModelReady) {
      final loading = _initSherpa().whenComplete(() {
        _sherpaLoading = null;
        notifyListeners();
        // Açılışta modeller arka planda yüklenirken dinleme başlatılamıyordu ve model hazır
        // olunca kimse başlatmıyordu: ekrana dokunana kadar robot duymuyordu.
        _scheduleAutoListen(delayMs: 300);
      });
      _sherpaLoading = loading;
      if (waitForModels) await loading;
    }
    await _initVad();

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
    final deferred = _deferredResult;
    _deferredResult = null;
    if (deferred != null && onResult != null) {
      // Robot konuşurken yazıya dökülen cümle: şimdi cevaplansın.
      _lastRecognizedText = deferred;
      Future.microtask(() => onResult?.call(deferred));
      return;
    }
    if (_earlyArmed && _state == VoiceState.idle) {
      // Hemen ardından yeni bir cümle gelebilir; mikrofon açık kalır, kısa bekleyip dinlemeye geç.
      Future.delayed(const Duration(milliseconds: 150), () {
        if (_earlyArmed && _state == VoiceState.idle && _speakCompleter == null) _promoteEarlyListen();
      });
      return;
    }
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
    final seda = activeEngine == SttEngines.seda;
    final sttModel = seda ? ModelService.sedaModel : _modelService.activeSttModel;
    final sttDir = seda ? _modelService.sedaDir : _modelService.sttModelDir;
    final sep = Platform.pathSeparator;
    return SherpaPaths(
      withTts: _modelService.isTtsModelReady,
      ttsModel: _modelService.ttsModelPath,
      ttsTokens: _modelService.ttsTokensFile,
      espeakDir: _modelService.espeakDataDir,
      lengthScale: _modelService.isRoboticVoice ? 1.8 : 1.0,
      ttsEngine: _modelService.activeTtsModel.engine,
      ttsVoices: _modelService.ttsVoicesFile,
      ttsSid: _modelService.activeTtsModel.speakerId,
      withStt: seda
          ? _modelService.isSedaReady
          : _modelService.isSttModelReady && activeEngine == SttEngines.whisper,
      sttEncoder: '$sttDir$sep${sttModel.encoderFile}',
      sttDecoder: '$sttDir$sep${sttModel.decoderFile}',
      sttTokens: '$sttDir$sep${sttModel.tokensFile}',
      sttKind: seda ? 'transducer' : 'whisper',
      sttJoiner: seda ? '$sttDir$sep${sttModel.joinerFile}' : '',
      // Seda tek iş parçacığıyla da çok hızlı; tabletin geri kalanını yormasın.
      sttThreads: seda ? 1 : sttThreadCount(),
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
      if (paths.withStt) await writeSttLoadMarker(_modelService.activeSttId);
      final ttsStart =
          paths.withTts ? SherpaWorker.start(paths, role: 'tts') : Future<SherpaWorker?>.value(null);
      final sttStart = paths.withStt
          ? SherpaWorker.start(paths, role: 'stt', timeout: _sttLoadTimeout)
          : Future<SherpaWorker?>.value(null);
      // Konuşma sesi küçük ve hızlı açılır; ses tanımayı beklemeden kullanılabilsin.
      _ttsWorker = await ttsStart;
      if (_ttsWorker?.hasTts == true) {
        _useSherpa = true;
        notifyListeners();
      }
      _sttWorker = await sttStart;
      debugPrint('Sherpa işçileri (TTS: ${_ttsWorker?.hasTts}, STT: ${_sttWorker?.hasStt})');

      // Tablette büyük model açılamadıysa ana iş parçacığında bir daha denemek ekranı dondurur
      // ve yarım kalan ilk denemeyle birlikte belleği iki katına çıkarıp uygulamayı çökertir.
      // Bunun yerine indirilmiş daha hafif bir modeli arka planda dene.
      if (paths.withStt && _sttWorker?.hasStt != true && _isMobile) {
        _sttWorker?.dispose();
        _sttWorker = null;
        final lighter = _lighterDownloadedStt(_modelService.activeSttId);
        if (lighter != null) {
          debugPrint('${_modelService.activeSttId} açılamadı; $lighter deneniyor');
          sttFallbackFrom = _modelService.activeSttId;
          _modelService.setActiveStt(lighter);
          await writeSttLoadMarker(lighter);
          _sttWorker = await SherpaWorker.start(_paths(), role: 'stt', timeout: _sttLoadTimeout);
        }
      }
      await clearSttLoadMarker();
    }

    // İşçi açılamadıysa eski yöntem: ana iş parçacığında. Tablette yalnızca konuşma sesi
    // (küçük model) için; ses tanıma modeli ana iş parçacığında açılmaz.
    if (paths.withTts && _ttsWorker?.hasTts != true) {
      try {
        _sherpaTts = paths.createTts();
      } catch (e) {
        debugPrint('Sherpa TTS init error: $e');
        _sherpaTts = null;
      }
    }
    if (paths.withStt && _sttWorker?.hasStt != true && !_isMobile) {
      try {
        _sherpaRecognizer = _paths().createRecognizer();
      } catch (e) {
        debugPrint('Sherpa STT init error: $e');
        _sherpaRecognizer = null;
      }
    }
    _useSherpa = canSpeak || canListen;
    debugPrint('Using sherpa_onnx: $_useSherpa (TTS: $canSpeak, STT: $canListen)');
  }

  static bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  /// Ses tanıma modelinin açılması için beklenen en uzun süre. Zayıf tabletlerde büyük
  /// modelin açılması bir dakikayı geçebilir; erken vazgeçmek ikinci bir yükleme başlatır.
  static Duration get _sttLoadTimeout =>
      _isMobile ? const Duration(minutes: 4) : const Duration(seconds: 90);

  /// Açılamayıp yerine daha hafif model kullanılan ses tanıma modeli (ayarlarda gösterilir).
  String? sttFallbackFrom;

  /// [current]'ten daha hafif ve indirilmiş ilk ses tanıma modeli.
  String? _lighterDownloadedStt(String current) {
    const order = ModelService.sttPreference;
    final i = order.indexOf(current);
    if (i < 0) return null;
    for (final id in order.skip(i + 1)) {
      final m = ModelService.availableSttModels.where((x) => x.id == id);
      if (m.isNotEmpty && _modelService.isSttModelDownloaded(m.first)) return id;
    }
    return null;
  }

  /// Ses tanıma modeli açılırken uygulama kapanırsa (bellek yetmedi) bir sonraki açılışta
  /// anlaşılsın diye açmadan önce bırakılan işaret.
  static Future<File?> _sttMarkerFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}${Platform.pathSeparator}stt_loading.txt');
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeSttLoadMarker(String modelId) async {
    try {
      await (await _sttMarkerFile())?.writeAsString(modelId, flush: true);
    } catch (_) {}
  }

  static Future<void> clearSttLoadMarker() async {
    try {
      final f = await _sttMarkerFile();
      if (f != null && f.existsSync()) await f.delete();
    } catch (_) {}
  }

  /// Önceki açılışta ses tanıma modeli açılırken uygulama kapandıysa o modelin kimliği.
  /// Okunduktan sonra işaret silinir.
  static Future<String?> takeSttCrashMarker() async {
    try {
      final f = await _sttMarkerFile();
      if (f == null || !f.existsSync()) return null;
      final id = (await f.readAsString()).trim();
      await f.delete();
      return id.isEmpty ? null : id;
    } catch (_) {
      return null;
    }
  }

  /// Ses tanımanın çekirdek sayısı için elle seçilen değer (0 = otomatik).
  static int sttThreadsOverride = 0;

  /// Ses tanımada kullanılacak çekirdek sayısı.
  /// Tablette (Android) 2: kalan çekirdekler yüz animasyonuna ve dinlemeye kalır, yüz takılmaz.
  /// Bilgisayarda çekirdeklerin yarısı, 2 ile 4 arası.
  static int sttThreadCount() {
    if (sttThreadsOverride > 0) return sttThreadsOverride.clamp(1, 8);
    try {
      final cores = Platform.numberOfProcessors;
      if (Platform.isAndroid || Platform.isIOS) return cores >= 4 ? 2 : 1;
      return (cores ~/ 2).clamp(2, 4);
    } catch (_) {
      return 2;
    }
  }

  /// Silero VAD modelini uygulamanın içinden çıkarıp konuşma algılayıcıyı başlatır.
  Future<void> _initVad() async {
    if (kIsWeb || _vad != null) return;
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}silero_vad.onnx');
      final data = await rootBundle.load('assets/models/silero_vad.onnx');
      if (!file.existsSync() || file.lengthSync() != data.lengthInBytes) {
        await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      }
      _vad = await VadWorker.start(file.path);
      _vad?.onUpdate = _onVadUpdate;
      debugPrint('Akıllı dinleme (VAD): ${_vad != null}');
    } catch (e) {
      debugPrint('Akıllı dinleme açılamadı: $e');
      _vad = null;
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
      _sttWorker = await SherpaWorker.start(paths, role: 'stt', timeout: _sttLoadTimeout);
      return canListen;
    } finally {
      _restartingStt = false;
    }
  }

  Future<void> reinitialize() async {
    // Önceki açılış bitmeden yenisini başlatmak iki modeli aynı anda belleğe alır.
    final pending = _sherpaLoading;
    if (pending != null) await pending;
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
    if (usingSystemStt) {
      await _startSystemListening();
      return;
    }
    if (_earlyArmed && _streamMode) {
      // Mikrofon zaten açık (robotun konuşmasının sonundan beri): onu kullan.
      _promoteEarlyListen();
      return;
    }

    _state = VoiceState.listening;
    _lastRecognizedText = '';
    _speechDetected = false;
    notifyListeners();
    await _startRecording();
  }


  /// Ses tanıma motorunu (Whisper / Android / Seda) cihaza ve ayara göre seçer.
  void decideEngine() {
    final forced = _forcedEngine;
    if (forced != null && sttEngineSetting == SttEngines.auto) {
      engineChoice = SttEngineChoice(forced, _forcedReason);
    } else {
      engineChoice = decideSttEngine(
        setting: sttEngineSetting,
        android: SystemStt.supported,
        systemAvailable: sysInfo.available,
        ramMb: ModelService.deviceRamMb(),
        strongRamMb: ModelService.turboMinRamMbMobile,
        whisperReady: _modelService.isSttModelReady,
        whisperSlow: whisperSlow,
        sedaSupported: _modelService.isSedaReady,
      );
    }
    micDiag.engine = SttEngines.label(engineChoice.engine);
    debugPrint('Ses tanıma motoru: $engineChoice');
  }

  /// Whisper yerine geçebilecek hafif bir motor var mı?
  bool get hasLightEngine => (SystemStt.supported && sysInfo.available) || _modelService.isSedaReady;

  /// Ayarlardan motor seçimi değişti: yeni motorla yeniden açılır.
  Future<void> switchEngine(String setting) async {
    sttEngineSetting = setting;
    _forcedEngine = null;
    await cancelListening();
    await reinitialize();
    _scheduleAutoListen(delayMs: 300);
  }

  /// Otomatikte, çalışırken başka motora geçer (ör. mikrofon ses vermedi, internet yok).
  Future<void> _fallbackEngine(String engine, String reason) async {
    if (sttEngineSetting != SttEngines.auto || activeEngine == engine) return;
    HeardLog.instance.add('(ses tanıma)', '${SttEngines.label(engine)} kullanılacak: $reason');
    _forcedEngine = engine;
    _forcedReason = reason;
    await cancelListening();
    if (engine == SttEngines.system) {
      // Android tanıması uygulamanın modellerine gerek duymaz; yeniden yüklemeye gerek yok.
      decideEngine();
      notifyListeners();
    } else {
      await reinitialize();
    }
    _scheduleAutoListen(delayMs: 300);
  }

  // ---------------- Android ses tanıma ----------------

  Future<void> _startSystemListening() async {
    if (_sysActive) return;
    // Android tanıması da mikrofon izni ister; izni ilk kez burada sorarız.
    try {
      if (!await _recorder.hasPermission()) {
        _micPermissionDenied();
        notifyListeners();
        return;
      }
      micDiag.permissionDenied = false;
    } catch (_) {}
    _state = VoiceState.listening;
    _lastRecognizedText = '';
    _speechDetected = false;
    _sysActive = true;
    _sysReady = false;
    _sysStartAt = DateTime.now();
    micDiag
      ..engine = SttEngines.label(SttEngines.system)
      ..config = sysInfo.description
      ..rate = 0
      ..state = 'Başlatılıyor'
      ..updatedAt = DateTime.now();
    notifyListeners();
    final ok = await _sys.start(
      preferOffline: sysPreferOffline,
      onDevice: true,
      muteBeep: sysMuteBeep,
      silenceMs: silenceMs,
    );
    if (!_sysActive) return; // bu arada iptal edildi
    if (!ok) {
      _sysDone();
      _sysErrors++;
      micDiag.lastError = 'Android ses tanıma başlatılamadı';
      _state = VoiceState.idle;
      notifyListeners();
      _sysRestart(systemSttRestartDelayMs(5, _sysErrors));
      return;
    }
    _sysWatchdog?.cancel();
    _sysWatchdog = Timer(Duration(seconds: maxListenSec + 8), () {
      // Tanıyıcı ne sonuç ne hata verdi: takılmasın, baştan başlasın.
      if (!_sysActive) return;
      debugPrint('Android ses tanıma cevap vermedi, yeniden başlatılıyor');
      _sys.cancel();
      _sysDone();
      if (_state == VoiceState.listening || _state == VoiceState.thinking) {
        _state = VoiceState.idle;
        notifyListeners();
      }
      _scheduleAutoListen(delayMs: 300);
    });
  }

  void _sysDone() {
    _sysActive = false;
    _sysReady = false;
    _sysWatchdog?.cancel();
    _sysWatchdog = null;
    _utteranceTimer?.cancel();
    _utteranceTimer = null;
    _micLevel = 0;
  }

  void _sysRestart(int delayMs) {
    if (!_autoListen || isSuspended) return;
    Future.delayed(Duration(milliseconds: delayMs), () {
      if (_state == VoiceState.idle && _autoListen && !isSuspended && _speakCompleter == null && usingSystemStt) {
        startListening();
      }
    });
  }

  void _onSysEvent(Map<String, dynamic> e) {
    final kind = e['e'];
    switch (kind) {
      case 'started':
      case 'ready':
        if (!_sysActive) return;
        _sysReady = kind == 'ready';
        micDiag
          ..state = _sysReady ? 'Dinliyor' : 'Başlatılıyor'
          ..updatedAt = DateTime.now();
        if (_sysReady) notifyListeners();
        return;
      case 'begin':
        if (!_sysActive) return;
        _speechDetected = true;
        _utteranceTimer?.cancel();
        _utteranceTimer = Timer(Duration(seconds: maxUtteranceSec), () {
          if (_sysActive) _sys.stop();
        });
        return;
      case 'rms':
        if (!_sysActive) return;
        final v = (e['v'] as num?)?.toDouble() ?? -2;
        final level = ((v + 2) / 12).clamp(0.0, 1.0);
        final db = -50 + level * 40;
        lastDb = db;
        lastDbAt = DateTime.now();
        micDiag
          ..lastDb = db
          ..chunks += 1;
        if ((level - _micLevel).abs() > 0.05) {
          _micLevel = level;
          notifyListeners();
        }
        return;
      case 'partial':
        final raw = e['t'];
        final t = (raw is List && raw.isNotEmpty ? '${raw.first}' : raw is String ? raw : '').trim();
        if (t.isNotEmpty) onPartialResult?.call(t);
        return;
      case 'end':
        if (!_sysActive) return;
        _sysEndAt = DateTime.now();
        micDiag.state = 'Yazıya çeviriyor';
        if (_state == VoiceState.listening) {
          _state = VoiceState.thinking;
          _micLevel = 0;
          notifyListeners();
        }
        return;
      case 'fallback':
        micDiag.lastError = 'Cihaz içi tanıma çalışmadı, normal Android tanımasına geçildi';
        return;
      case 'result':
        _onSysResult(e);
        return;
      case 'error':
        _onSysError((e['code'] as num?)?.toInt() ?? 0);
        return;
    }
  }

  void _onSysResult(Map<String, dynamic> e) {
    if (!_sysActive) return;
    _sysDone();
    final alts = [for (final x in (e['t'] as List? ?? const [])) '$x'.trim()];
    final picker = pickAlternative;
    var text = picker != null ? picker(alts) : (alts.isEmpty ? '' : alts.first);
    text = text.trim();
    _sysErrors = 0;
    _sysNetErrors = 0;
    _sysQuickQuiet = 0;
    final end = _sysEndAt;
    lastSttMs = end == null ? 0 : DateTime.now().difference(end).inMilliseconds;
    lastSttModel = e['onDevice'] == true ? 'Android ses tanıma (cihazda)' : 'Android ses tanıma';
    micDiag
      ..lastError = ''
      ..state = 'Duydu'
      ..updatedAt = DateTime.now();
    debugPrint('Android ses tanıma: $alts -> "$text"');
    if (!usableText(text)) {
      if (_state != VoiceState.speaking) _state = VoiceState.idle;
      notifyListeners();
      _scheduleAutoListen(delayMs: 250);
      return;
    }
    if (_state == VoiceState.speaking) {
      _deferredResult = text;
      HeardLog.instance.add(text, 'Robot konuşmaya başlamıştı, konuşma bitince cevaplanacak');
      return;
    }
    _state = VoiceState.idle;
    _lastRecognizedText = text;
    notifyListeners();
    onResult?.call(text);
  }

  void _onSysError(int code) {
    if (!_sysActive) return;
    final heardSpeech = _speechDetected;
    final started = _sysStartAt;
    _sysDone();
    if (_state == VoiceState.listening || _state == VoiceState.thinking) _state = VoiceState.idle;
    micDiag.updatedAt = DateTime.now();

    if (code == 9) {
      _micPermissionDenied();
      notifyListeners();
      return;
    }
    if (systemSttQuietError(code)) {
      micDiag.state = 'Dinliyor';
      if (code == 7 && heardSpeech && onUnclear != null) {
        // Biri konuştu ama anlaşılamadı: cevapsız bırakma.
        _sysQuickQuiet = 0;
        notifyListeners();
        onUnclear!.call();
        return;
      }
      // Sessizlikte tanıyıcı birkaç saniyede bir "kimse konuşmadı" der; hemen yeniden dinle.
      // Ama hiç dinlemeden art arda hata veriyorsa (tanıyıcı bozuk) aralığı aç.
      final listenedMs = started == null ? 0 : DateTime.now().difference(started).inMilliseconds;
      _sysQuickQuiet = listenedMs < 1500 ? _sysQuickQuiet + 1 : 0;
      notifyListeners();
      _sysRestart(systemSttRestartDelayMs(code, _sysQuickQuiet));
      return;
    }

    _sysErrors++;
    final why = systemSttErrorText(code);
    micDiag
      ..lastError = why
      ..state = 'Hata, yeniden denenecek';
    HeardLog.instance.add('(Android ses tanıma)', why);
    if (systemSttNetworkError(code) || code == 12 || code == 13) _sysNetErrors++;
    notifyListeners();
    if (_sysNetErrors >= 3 && _modelService.isSedaReady) {
      unawaited(_fallbackEngine(SttEngines.seda,
          'Android ses tanıma çalışmadı ($why), internetsiz Seda modeline geçildi'));
      return;
    }
    _sysRestart(systemSttRestartDelayMs(code, _sysErrors));
  }

  // ---------------- Mikrofon denetimi ----------------

  void _micPermissionDenied() {
    if (!micDiag.permissionDenied) {
      HeardLog.instance.add('(mikrofon)', 'Mikrofon izni verilmedi; robot duyamaz');
    }
    micDiag
      ..permissionDenied = true
      ..state = 'Mikrofon izni yok'
      ..updatedAt = DateTime.now();
  }

  void _armCaptureCheck() {
    _captureTimer?.cancel();
    if (_captureOk) return;
    _captureTimer = Timer(const Duration(milliseconds: 3200), _checkCapture);
  }

  Future<void> _checkCapture() async {
    if (!_streamMode || _captureOk) return;
    final start = _streamStartAt;
    final elapsed = start == null ? 0 : DateTime.now().difference(start).inMilliseconds;
    final v = micVerdict(elapsedMs: elapsed, samples: micDiag.samples, nonZero: micDiag.nonZero);
    if (v == MicVerdict.wait) {
      _armCaptureCheck();
      return;
    }
    if (v == MicVerdict.ok) {
      _markCaptureOk();
      return;
    }
    final why = v == MicVerdict.noData ? 'hiç ses gelmedi' : 'gelen ses hep sıfır (sessiz)';
    debugPrint('Mikrofon ${micConfig.label}: $why');
    HeardLog.instance.add('(mikrofon)', 'Mikrofondan ${micConfig.label} ayarıyla $why');
    final wasListening = _state == VoiceState.listening;
    await cancelListening();
    if (_nextMicConfig(why)) {
      if (wasListening) unawaited(startListening());
      return;
    }
    _captureFailed('mikrofondan ses alınamadı ($why)');
  }

  void _markCaptureOk() {
    _captureOk = true;
    _captureTimer?.cancel();
    micDiag
      ..captureFailed = false
      ..state = 'Dinliyor'
      ..updatedAt = DateTime.now();
    onMicConfigChanged?.call(_micCfgIndex);
  }

  /// Sıradaki mikrofon ayarına geçer; ayar kalmadıysa false.
  bool _nextMicConfig(String why) {
    final list = micConfigs;
    micDiag.lastError = '${micConfig.label}: $why';
    if (_micCfgIndex + 1 >= list.length) return false;
    _micCfgIndex++;
    _captureOk = false;
    debugPrint('Mikrofon ayarı değişti: ${micConfig.label}');
    return true;
  }

  void _captureFailed(String why) {
    _captureTimer?.cancel();
    micDiag
      ..captureFailed = true
      ..state = 'Mikrofondan ses alınamıyor'
      ..lastError = why
      ..updatedAt = DateTime.now();
    HeardLog.instance.add('(mikrofon)', 'Mikrofondan ses alınamadı: $why');
    _micCfgIndex = 0;
    _captureOk = false;
    if (_state == VoiceState.listening) _state = VoiceState.idle;
    notifyListeners();
    if (sysInfo.available && !usingSystemStt) {
      // Android'in tanıması mikrofonu kendi yoluyla açar; bizim kaydımız çalışmasa da duyabilir.
      unawaited(_fallbackEngine(SttEngines.system,
          'mikrofon uygulamaya ses vermedi, Android ses tanıma kendi mikrofon yolunu kullanıyor'));
      return;
    }
    _captureRetry?.cancel();
    _captureRetry = Timer(const Duration(seconds: 30), () => _scheduleAutoListen(delayMs: 0));
  }

  /// Yönetim ekranındaki "Mikrofonu yeniden dene" düğmesi.
  Future<void> retryMic() async {
    _micCfgIndex = 0;
    _captureOk = false;
    micDiag
      ..captureFailed = false
      ..lastError = ''
      ..permissionDenied = false
      ..resetCounters();
    _forcedEngine = null;
    await cancelListening();
    final before = activeEngine;
    decideEngine();
    if (before != activeEngine && (before == SttEngines.seda || activeEngine == SttEngines.seda)) {
      await reinitialize();
    }
    notifyListeners();
    _scheduleAutoListen(delayMs: 200);
  }

  RecordConfig _recordConfig(AudioEncoder encoder) => RecordConfig(
        encoder: encoder,
        numChannels: 1,
        // Dosyaya kayıtta (eski yöntem) hep 16 kHz; akışta gerekirse 48/44,1 kHz alınıp çevrilir.
        sampleRate: encoder == AudioEncoder.wav ? 16000 : micConfig.rate,
        bitRate: 256000,
        autoGain: micConfig.autoGain,
        noiseSuppress: noiseSuppress,
        // Robot konuşurken dinlemediği için yankı gidermeye gerek yok; bazı tabletlerde
        // yankı giderme ses yolunu "telefon görüşmesi" kipine alıp hoparlörü kısıyor.
        echoCancel: false,
        androidConfig: AndroidRecordConfig(
          audioSource: androidSource(micConfig.source),
          manageBluetooth: false,
        ),
      );

  Future<void> _startRecording() async {
    if (vadActive) {
      if (await _startStreamRecording()) return;
      // Akış kaydı açılamadıysa eski yönteme (dosyaya kayıt) dön.
    }
    await _startFileRecording();
  }

  /// Akıllı dinleme: mikrofon sesi parça parça gelir, konuşma algılayıcıya verilir.
  Future<bool> _startStreamRecording() async {
    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        debugPrint('Microphone permission denied');
        _micPermissionDenied();
        _state = VoiceState.idle;
        notifyListeners();
        return true;
      }
      micDiag.permissionDenied = false;
      _resetStreamState();
      _vad!.begin();
      final cfg = micConfig;
      _resampler = cfg.rate == 16000 ? null : Resampler16k(cfg.rate);
      micDiag
        ..engine = 'Whisper (cihazda)'
        ..config = cfg.label
        ..rate = cfg.rate
        ..resetCounters()
        ..state = _captureOk ? 'Dinliyor' : 'Mikrofon açıldı, ses bekleniyor'
        ..updatedAt = DateTime.now();
      _streamStartAt = DateTime.now();
      final stream = await _recorder.startStream(_recordConfig(AudioEncoder.pcm16bits));
      _streamMode = true;
      _streamSub = stream.listen(_onAudioChunk, onError: (e) {
        debugPrint('Mikrofon akışı: $e');
        micDiag.lastError = '$e';
      });
      _armCaptureCheck();
      return true;
    } catch (e) {
      debugPrint('Akış kaydı açılamadı: $e');
      micDiag.lastError = 'Mikrofon açılamadı (${micConfig.label}): $e';
      _streamMode = false;
      await _streamSub?.cancel();
      _streamSub = null;
      try {
        if (await _recorder.isRecording()) await _recorder.stop();
      } catch (_) {}
      // Bu ayarla açılmadı: sıradaki ayarı dene (ör. 48 kHz, normal mikrofon).
      if (_nextMicConfig('açılamadı')) return _startStreamRecording();
      // Hiçbir akış ayarı açılmadı: eski dosyaya kayıt yöntemini dene.
      return false;
    }
  }

  void _resetStreamState() {
    _chunks.clear();
    _bufOffset = 0;
    _bufLen = 0;
    _carryByte = null;
    _spans.clear();
    _speechDetected = false;
    _vadSpeaking = false;
    _voicedMs = 0;
    _peakDb = -160;
    _finishing = false;
    _utteranceTimer?.cancel();
    _utteranceTimer = null;
  }

  /// Konuşma başlamadan önce tutulan ses (ilk hece kırpılmasın diye).
  static const int _preRollSamples = 16000 * 2;

  void _onAudioChunk(Uint8List bytes) {
    if (!_streamMode || _finishing) return;
    if (_state != VoiceState.listening && !_earlyArmed) return;
    // 16 bit örnekler; parça tek sayıda bayt ile bölünmüş olabilir.
    var data = bytes;
    if (_carryByte != null) {
      data = Uint8List(bytes.length + 1)
        ..[0] = _carryByte!
        ..setRange(1, bytes.length + 1, bytes);
      _carryByte = null;
    }
    if (data.length.isOdd) {
      _carryByte = data.last;
      data = Uint8List.sublistView(data, 0, data.length - 1);
    }
    final n = data.length ~/ 2;
    if (n == 0) return;
    final bd = ByteData.sublistView(data);
    var f = Float32List(n);
    double sum = 0;
    var nz = 0;
    for (var i = 0; i < n; i++) {
      final raw = bd.getInt16(i * 2, Endian.little);
      if (raw != 0) nz++;
      final v = raw / 32768.0;
      f[i] = v;
      sum += v * v;
    }
    micDiag.chunks++;
    micDiag.samples += n;
    micDiag.nonZero += nz;
    if (nz > 0 && !_captureOk) _markCaptureOk();
    if (_resampler != null) {
      f = _resampler!.process(f);
      if (f.isEmpty) return;
    }
    if (_earlyArmed) {
      // Robot hâlâ konuşuyor: sesi biriktir, VAD'a verme (kendi sesini konuşma sanmasın).
      _armEarlyChunk(f, math.sqrt(sum / n));
      return;
    }
    _chunks.add(f);
    _bufLen += f.length;
    _vad!.feed(f);

    // Ses düzeyi: yüzdeki mikrofon göstergesi ve gürültü uyarısı için.
    final rms = math.sqrt(sum / n);
    final db = rms > 0 ? 20 * math.log(rms) / math.ln10 : -160.0;
    lastDb = db;
    lastDbAt = DateTime.now();
    micDiag.lastDb = db;
    _micLevel = ((db + 50) / 40).clamp(0.0, 1.0);
    if (_vadSpeaking) {
      if (db > _peakDb) _peakDb = db;
    } else if (db.isFinite) {
      _noiseFloorDb = db < _noiseFloorDb
          ? _noiseFloorDb * 0.7 + db * 0.3
          : _noiseFloorDb + (db - _noiseFloorDb) * 0.03;
      _noiseFloorDb = _noiseFloorDb.clamp(-70.0, -25.0);
    }

    // Konuşma yokken eski sesi at (bellek dolmasın); konuşma başladıysa hepsini tut.
    if (!_speechDetected) {
      while (_chunks.length > 1 && _bufLen - _chunks.first.length >= _preRollSamples) {
        _bufLen -= _chunks.first.length;
        _bufOffset += _chunks.first.length;
        _chunks.removeAt(0);
      }
    }
  }

  void _onVadUpdate(bool speaking, List<SpeechSpan> spans) {
    if (!_streamMode || _state != VoiceState.listening || _finishing) return;
    _spans.addAll(spans);
    final wasSpeaking = _vadSpeaking;
    _vadSpeaking = speaking;
    if (speaking || spans.isNotEmpty) {
      if (!_speechDetected) {
        _speechDetected = true;
        debugPrint('Konuşma algılandı (VAD)');
        _utteranceTimer?.cancel();
        _utteranceTimer = Timer(Duration(seconds: maxUtteranceSec), () {
          debugPrint('En uzun konuşma süresi doldu');
          stopListening();
        });
        notifyListeners();
      }
    }
    if (speaking) {
      _silenceTimer?.cancel();
      _silenceTimer = null;
    } else if (_speechDetected && _silenceTimer == null) {
      // Algılayıcı sessizliği ~0,3 sn gecikmeyle bildirir; bekleme süresinden düş.
      final wait = math.max(300, silenceMs - 300);
      _silenceTimer = Timer(Duration(milliseconds: wait), () => stopListening());
    }
    if (wasSpeaking != speaking) notifyListeners();
  }

  /// Akış kaydını bitirir; konuşma bölümlerini kesip döndürür (yoksa null).
  Future<Float32List?> _finishStream() async {
    _finishing = true;
    await _streamSub?.cancel();
    _streamSub = null;
    try {
      if (await _recorder.isRecording()) await _recorder.stop();
    } catch (_) {}
    _streamMode = false;
    final rest = await _vad!.finish();
    _spans.addAll(rest);
    if (!_speechDetected && _spans.isEmpty) return null;
    final audio = Float32List(_bufLen);
    var pos = 0;
    for (final c in _chunks) {
      audio.setRange(pos, pos + c.length, c);
      pos += c.length;
    }
    _chunks.clear();
    var spans = List<SpeechSpan>.from(_spans);
    if (spans.isEmpty) {
      // Algılayıcı konuşmayı bölüm olarak bitiremediyse kaydın kendisini kullan.
      spans = [SpeechSpan(_bufOffset, _bufLen)];
    }
    _voicedMs = SpeechAssembler.voicedMs(spans);
    return SpeechAssembler.assemble(audio, _bufOffset, spans);
  }

  Future<void> _startFileRecording() async {
    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        debugPrint('Microphone permission denied');
        _micPermissionDenied();
        _state = VoiceState.idle;
        notifyListeners();
        return;
      }
      micDiag
        ..config = 'dosyaya kayıt, 16 kHz'
        ..rate = 16000
        ..state = 'Dinliyor (eski yöntem)'
        ..updatedAt = DateTime.now();

      final recordPath = '$_tempDir${Platform.pathSeparator}stt_recording.wav';

      _streamMode = false;
      await _recorder.start(_recordConfig(AudioEncoder.wav), path: recordPath);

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
              _utteranceTimer?.cancel();
              _utteranceTimer = Timer(Duration(seconds: maxUtteranceSec), () => stopListening());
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
      // Eskiden burada sessizce bekleniyordu: robot bir daha hiç dinlemiyordu.
      _captureFailed('mikrofon hiçbir yöntemle açılamadı: $e');
    }
  }

  Future<void> _restartRecording() async {
    if (_streamMode) return; // akış kaydında eski ses zaten atılıyor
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
    _utteranceTimer?.cancel();
    _utteranceTimer = null;
    _recordingTimer?.cancel();
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _amplitudePoller?.cancel();
    _micLevel = 0;
  }

  /// Dinlemeyi bırakır ve kaydı çöpe atar (sonuç üretmez).
  Future<void> cancelListening() async {
    _stopTimers();
    _captureTimer?.cancel();
    if (_sysActive) {
      _sysDone();
      await _sys.cancel();
    }
    _earlyArmed = false;
    _earlyTimer?.cancel();
    if (_streamMode) {
      _finishing = true;
      _streamMode = false;
      await _streamSub?.cancel();
      _streamSub = null;
      _chunks.clear();
      _vadSpeaking = false;
    }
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
    if (_sysActive) {
      // Android tanıması sonucu kendisi getirir (olay olarak).
      _utteranceTimer?.cancel();
      await _sys.stop();
      return;
    }
    _stopTimers();
    if (_streamMode) {
      if (_finishing) return;
      Float32List? speech;
      try {
        speech = await _finishStream();
      } catch (e) {
        debugPrint('Akış kaydı bitirilemedi: $e');
      }
      _vadSpeaking = false;
      if (_state != VoiceState.listening) return;
      if (speech == null || speech.isEmpty) {
        _state = VoiceState.idle;
        notifyListeners();
        _scheduleAutoListen(delayMs: 300);
        return;
      }
      await _processSamples(speech, _voicedMs, prepared: false);
      return;
    }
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
    return _sherpaRecognizer!.recognize(samples, 16000);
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
      await _processSamples(raw ?? Float32List(0), voicedMs, prepared: false);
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

  /// Duyulan sesi yazıya çevirir ve sonucu iletir.
  Future<void> _processSamples(Float32List raw, int voicedMs, {required bool prepared}) async {
    try {
      if (voicedMs < _minVoicedMs || raw.isEmpty) {
        _state = VoiceState.idle;
        notifyListeners();
        _scheduleAutoListen(delayMs: 300);
        return;
      }
      if (_state != VoiceState.thinking) {
        _state = VoiceState.thinking;
        notifyListeners();
      }
      final prepped = prepared ? raw : AudioPrep.prepare(raw, 16000);
      final samples = AudioPrep.padShort(prepped, 16000);
      if (samples.isEmpty) {
        _state = VoiceState.idle;
        notifyListeners();
        _scheduleAutoListen(delayMs: 300);
        return;
      }

      final sw = Stopwatch()..start();
      final text = _cleanWhisperText((await _recognize(samples)) ?? '');
      lastSttMs = sw.elapsedMilliseconds;
      lastSttModel = _modelService.activeSttModel.name;
      lastSttAudioMs = samples.length * 1000 ~/ 16000;
      debugPrint('STT result: "$text" (${lastSttMs} ms, ${lastSttAudioMs} ms ses)');

      if (_state != VoiceState.thinking) {
        // Bu arada robot başka bir şey söylemeye başladı (duyuru, sayaç vb.). Eskiden duyulan
        // cümle burada çöpe gidiyordu ("düşündü, cevap vermedi"); şimdi konuşma bitince iletilir.
        if (usableText(text)) {
          if (_state == VoiceState.speaking) {
            _deferredResult = text;
            HeardLog.instance.add(text, 'Robot konuşmaya başlamıştı, konuşma bitince cevaplanacak');
          } else {
            _lastRecognizedText = text;
            onResult?.call(text);
          }
        }
        return;
      }

      _state = VoiceState.idle;
      if (usableText(text)) {
        _lastRecognizedText = text;
        notifyListeners();
        onResult?.call(text);
      } else if (voicedMs >= 600 && onUnclear != null) {
        // Belirgin bir konuşma vardı ama anlaşılamadı: cevapsız bırakma.
        notifyListeners();
        onUnclear!.call();
      } else {
        if (voicedMs >= 350) {
          HeardLog.instance.add(text.isEmpty ? '(boş)' : text, 'Kısa bir ses duyuldu, yazıya dökülemedi');
        }
        notifyListeners();
        _scheduleAutoListen(delayMs: 300);
      }
    } catch (e) {
      debugPrint('Process recording error: $e');
      _state = VoiceState.idle;
      notifyListeners();
      _scheduleAutoListen(delayMs: 800);
    }
  }

  /// Ses tanıma hız testi: kısa bir cümleyi (varsa robotun kendi sesiyle söyletip) yazıya
  /// çevirir ve süresini ölçer. İlk çalıştırma yavaş çıkarsa bir kez daha dener ve kısasını alır.
  Future<SttBenchmark?> benchmarkStt({String sentence = benchmarkSentence}) async {
    if (!canListen) return null;
    Float32List audio;
    TtsAudio? spoken;
    if (canSpeak) {
      try {
        spoken = await _synthesize(sentence, 1.0);
      } catch (_) {}
    }
    if (spoken != null && spoken.samples.isNotEmpty) {
      audio = AudioPrep.resample(spoken.samples, spoken.sampleRate, 16000);
    } else {
      // Konuşma sesi yoksa 4 saniyelik hafif gürültü (süre ölçümü için yeterli).
      final rng = math.Random(7);
      audio = Float32List(16000 * 4);
      for (var i = 0; i < audio.length; i++) {
        audio[i] = (rng.nextDouble() - 0.5) * 0.02;
      }
    }
    audio = AudioPrep.prepare(audio, 16000);
    String text = '';
    int best = 1 << 30;
    for (var attempt = 0; attempt < 2; attempt++) {
      final sw = Stopwatch()..start();
      final r = await _recognize(audio);
      final ms = sw.elapsedMilliseconds;
      if (r == null) return null;
      text = _cleanWhisperText(r);
      if (ms < best) best = ms;
      // İlk deneme makul çıktıysa ikinciye gerek yok.
      if (best < 2500) break;
    }
    return SttBenchmark(
      modelId: _modelService.activeSttId,
      threads: sttThreadCount(),
      ms: best,
      heard: text,
      expected: spoken != null ? sentence : '',
    );
  }

  static const String benchmarkSentence = 'Merhaba, bugün okulda resim dersi var mı?';

  /// Whisper sessizlikte bazen "Altyazı M.K." gibi uydurma metinler üretir; bunları ayıklar.
  String _cleanWhisperText(String t) => cleanWhisperText(t);

  /// Whisper'ın gürültüyü konuşma sanınca yazdığı etiketler. Metnin tamamı bunlardan biriyse
  /// çocuk bir şey söylememiş, Whisper yalnızca arka plandaki sesi adlandırmıştır.
  static const noiseLabels = {
    'muzik', 'jenerik', 'muzik jenerik', 'hareketli muzik', 'gerilim muzigi', 'aksiyon muzigi',
    'konusma', 'konusma sesleri', 'sesler', 'gurultu', 'alkis', 'alkislar', 'gulusmeler',
    'gulme', 'kahkaha', 'aglama', 'agliyor', 'bebek agliyor', 'kadin konusuyor',
    'erkek konusuyor', 'arapca konusuyor', 'arapca konusur', 'arapca konusurlar',
    'ingilizce konusuyor', 'yabanci dilde konusuyor', 'anlasilmayan konusma', 'sessizlik',
    'nefes', 'oksurur', 'oksuruk', 'kapi kapandi', 'telefon caliyor', 'zil sesi',
  };

  /// Whisper çıktısını temizler (sınamalarda doğrudan kullanılabilsin diye statik).
  static String cleanWhisperText(String t) {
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
    if (noiseLabels.contains(TextMatcher.normalize(text))) return '';
    return collapseRepeats(text);
  }

  /// Whisper takılınca aynı sözü üst üste yazar ("bu bir şeye bu bir şeye bu bir şeye…").
  /// Art arda üç ve daha fazla yinelenen 1–4 kelimelik öbekleri tek bir öbeğe indirir.
  static String collapseRepeats(String text) {
    var words = text.split(' ');
    if (words.length < 3) return text;
    String key(String w) => TextMatcher.normalize(w);
    var changed = true;
    while (changed) {
      changed = false;
      for (var n = 1; n <= 4 && !changed; n++) {
        for (var i = 0; i + 3 * n <= words.length && !changed; i++) {
          var reps = 1;
          while (i + (reps + 1) * n <= words.length) {
            var same = true;
            for (var k = 0; k < n; k++) {
              if (key(words[i + k]) != key(words[i + reps * n + k])) {
                same = false;
                break;
              }
            }
            if (!same) break;
            reps++;
          }
          // Yarım kalan son yineleme de ("… bu bir şeye bu") atılır.
          var end = i + reps * n;
          if (reps >= 3) {
            var k = 0;
            while (end + k < words.length && k < n && key(words[end + k]) == key(words[i + k])) {
              k++;
            }
            if (end + k == words.length) end += k;
            words = [...words.sublist(0, i + n), ...words.sublist(end)];
            changed = true;
          }
        }
      }
    }
    return words.join(' ');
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
      return _sherpaTts!.generate(text, speed);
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
    // Android tanıması bip sesini kısmak için sesi kapatmış olabilir: robotun sesi duyulsun.
    if (SystemStt.supported && (usingSystemStt || _sysActive)) await _sys.unmute();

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

      _scheduleEarlyListen(myTurn, durationMs);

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

  void _scheduleEarlyListen(int myTurn, int durationMs) {
    _earlyTimer?.cancel();
    if (!earlyListen || !_autoListen || !vadActive || !canListen || isSuspended || usingSystemStt) return;
    // Mikrofon konuşmanın başında açılır: robot konuşurken araya giren cevap da tutulur.
    _earlyTimer = Timer(Duration.zero, () => _armEarly(myTurn));
  }

  /// Robotun o anki sesi (zarf), hoparlör-mikrofon gecikmesi için çevresiyle birlikte.
  double _envAt(int msFromPlayStart) {
    if (_mouthEnvelope.isEmpty) return 0;
    final from = (msFromPlayStart - 350) ~/ _envelopeMs;
    final to = (msFromPlayStart + 120) ~/ _envelopeMs;
    double m = 0;
    for (var i = math.max(0, from); i <= to && i < _mouthEnvelope.length; i++) {
      if (_mouthEnvelope[i] > m) m = _mouthEnvelope[i];
    }
    return m;
  }

  /// Robot konuşurken gelen bir ses parçasını saklar ve araya giren konuşma var mı bakar.
  void _armEarlyChunk(Float32List f, double rms) {
    final start = _armTotal;
    _armTotal += f.length;
    double env = 0;
    final ps = _playStart, aa = _armAt;
    if (_state == VoiceState.speaking && ps != null && aa != null) {
      final ms = aa.difference(ps).inMilliseconds + start * 1000 ~/ 16000;
      env = _envAt(ms);
    }
    final noise = math.pow(10, _noiseFloorDb / 20).toDouble();
    final speech = _echo.add(start, f.length, rms, env, noise);
    _armChunks.add((data: f, speech: speech, env: env));
    _armSamples += f.length;
    while (_armChunks.length > 1 && _armSamples - _armChunks.first.data.length >= _earlyMaxSamples) {
      _armSamples -= _armChunks.first.data.length;
      _armDropped += _armChunks.first.data.length;
      _armChunks.removeAt(0);
    }
  }

  void _clearArm() {
    _armChunks.clear();
    _armSamples = 0;
    _armTotal = 0;
    _armDropped = 0;
    _armAt = null;
    _echo.reset();
  }

  /// Robot konuşurken tutulan sesten, dinlemeye geçerken kullanılacak kısmı çıkarır.
  /// Araya giren konuşma varsa onun başından itibaren (robotun sesinin baskın olduğu
  /// parçalar kısılarak); yoksa yalnızca son ~0,6 sn.
  Float32List _armTail() {
    final total = _armSamples;
    if (total == 0) return Float32List(0);
    final ss = _echo.speechStart;
    int from;
    if (ss != null) {
      from = math.max(_armDropped, ss - 16000 * 3 ~/ 10) - _armDropped;
    } else {
      from = total - math.min(total, _earlyKeepSamples);
    }
    final out = Float32List(total - from);
    var pos = 0; // tutulan sesteki konum
    var w = 0;
    for (final c in _armChunks) {
      final end = pos + c.data.length;
      if (end > from) {
        final s0 = math.max(0, from - pos);
        // Robotun sesi baskın ve çocuk konuşmuyor: kıs (tanıma robotun sözlerini yazmasın).
        final gain = (ss != null && !c.speech && c.env > 0.25) ? 0.12 : 1.0;
        for (var i = s0; i < c.data.length; i++) {
          out[w++] = c.data[i] * gain;
        }
      }
      pos = end;
    }
    return out;
  }

  /// Robotun konuşmasının son saniyesinde mikrofonu açar; ses birikir ama dinleme başlamaz.
  Future<void> _armEarly(int myTurn) async {
    if (myTurn != _ttsCounter || _state != VoiceState.speaking || _earlyArmed || _streamMode) return;
    if (!_autoListen || isSuspended) return;
    try {
      if (!await _recorder.hasPermission()) return;
      _resetStreamState();
      _clearArm();
      _armAt = DateTime.now();
      _earlyArmed = true;
      final stream = await _recorder.startStream(_recordConfig(AudioEncoder.pcm16bits));
      if (!_earlyArmed) {
        // Bu arada iptal edildi.
        try {
          await _recorder.stop();
        } catch (_) {}
        return;
      }
      _streamMode = true;
      _streamSub = stream.listen(_onAudioChunk, onError: (e) => debugPrint('Mikrofon akışı: $e'));
    } catch (e) {
      debugPrint('Erken dinleme açılamadı: $e');
      await _disarmEarly();
    }
  }

  /// Önceden açılan mikrofonu kapatır (konuşma kesildi, uyku, duyuru vb.).
  Future<void> _disarmEarly() async {
    _earlyTimer?.cancel();
    if (!_earlyArmed) return;
    _earlyArmed = false;
    _clearArm();
    if (_state == VoiceState.listening) return;
    _streamMode = false;
    await _streamSub?.cancel();
    _streamSub = null;
    _chunks.clear();
    _bufLen = 0;
    try {
      if (await _recorder.isRecording()) await _recorder.stop();
    } catch (_) {}
  }

  /// Robot sustu: önceden açık mikrofonla hemen dinlemeye geç, son ~0,6 sn sesi de kullan.
  void _promoteEarlyListen() {
    _earlyArmed = false;
    _earlyTimer?.cancel();
    if (!_streamMode || !_autoListen || isSuspended || !canListen || !vadActive) {
      unawaited(_disarmEarlyForce());
      _scheduleAutoListen();
      return;
    }
    final barge = _echo.speechStart != null;
    final tail = _armTail();
    _clearArm();
    if (barge) HeardLog.instance.add('(robot konuşurken)', 'Robot konuşurken biri konuştu, o kısım da dinleniyor');
    _resetStreamState();
    _vad!.begin();
    if (tail.isNotEmpty) {
      _chunks.add(tail);
      _bufLen = tail.length;
      _vad!.feed(tail);
    }
    _state = VoiceState.listening;
    _lastRecognizedText = '';
    notifyListeners();
    _recordingTimer?.cancel();
    _recordingTimer = Timer(Duration(seconds: maxListenSec), () {
      if (_speechDetected) {
        stopListening();
      } else {
        // Konuşma yoksa akışı kapatıp yeniden aç (eski ses birikmesin).
        unawaited(cancelListening().then((_) => _scheduleAutoListen(delayMs: 100)));
      }
    });
  }

  Future<void> _disarmEarlyForce() async {
    _streamMode = false;
    await _streamSub?.cancel();
    _streamSub = null;
    _chunks.clear();
    _bufLen = 0;
    try {
      if (await _recorder.isRecording()) await _recorder.stop();
    } catch (_) {}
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
    await _disarmEarly();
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
    _captureTimer?.cancel();
    _captureRetry?.cancel();
    _sysWatchdog?.cancel();
    if (_sysActive) _sys.cancel();
    _sys.dispose();
    _streamSub?.cancel();
    _vad?.dispose();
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

/// Ses tanıma hız testinin sonucu.
class SttBenchmark {
  final String modelId;
  final int threads;
  final int ms;
  final String heard;
  final String expected;
  const SttBenchmark({
    required this.modelId,
    required this.threads,
    required this.ms,
    this.heard = '',
    this.expected = '',
  });
}
