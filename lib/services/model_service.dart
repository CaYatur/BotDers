import 'dart:async';
import 'dart:io';
import 'ema_tts.dart';
import 'piper_patch.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:archive/archive.dart';

class ModelDownloadProgress {
  final String modelName;
  final String fileName;
  final int bytesReceived;
  final int totalBytes;
  final bool isExtracting;

  ModelDownloadProgress({
    required this.modelName,
    required this.fileName,
    required this.bytesReceived,
    required this.totalBytes,
    this.isExtracting = false,
  });

  double get progress => totalBytes > 0 ? bytesReceived / totalBytes : 0;
  String get progressText {
    if (isExtracting) return 'Çıkartılıyor...';
    if (totalBytes <= 0) return 'İndiriliyor...';
    final mbReceived = (bytesReceived / 1024 / 1024).toStringAsFixed(1);
    final mbTotal = (totalBytes / 1024 / 1024).toStringAsFixed(1);
    return '$mbReceived / $mbTotal MB';
  }
}

class TtsVoiceModel {
  final String id;
  final String name;
  final String description;
  final String archiveUrl;
  final String extractedDir;
  final String onnxFile;
  final int sizeMb;
  final bool isVirtual; // virtual = reuses another model's files
  final String? baseModelId; // which model it reuses
  /// Ham Piper sesi (Hugging Face): model ve ayar dosyası ayrı indirilir,
  /// cihazda sherpa-onnx'e uygun hale getirilir.
  final String? onnxUrl;
  final String? configUrl;

  /// Ses motoru: 'vits' (Piper) ya da 'kokoro'.
  final String engine;

  /// Çok sesli modellerde kullanılacak konuşmacı numarası.
  final int speakerId;

  /// Kokoro: sırayla birleştirilecek ses (stil) dosyaları.
  final List<String> voiceUrls;

  /// Harf okuyan sesler (EMA ailesi): klasöre kaydedilecek ad → indirme adresi.
  final Map<String, String> files;

  const TtsVoiceModel({
    required this.id,
    required this.name,
    required this.description,
    required this.archiveUrl,
    required this.extractedDir,
    required this.onnxFile,
    required this.sizeMb,
    this.isVirtual = false,
    this.baseModelId,
    this.onnxUrl,
    this.configUrl,
    this.engine = 'vits',
    this.speakerId = 0,
    this.voiceUrls = const [],
    this.files = const {},
  });

  bool get isKokoro => engine == 'kokoro';

  /// EMA Lightning, Okur ya da Ahenk Cep: sherpa yerine uygulamanın kendi motoruyla çalışır,
  /// eSpeak verisi gerekmez.
  bool get isLetterVoice => EmaVoiceFiles.kindOf(engine) != null || engine == 'tinyvoca';
  bool get isRawPiper => !isKokoro && !isLetterVoice && onnxUrl != null && configUrl != null;
}

class SttModelOption {
  final String id;
  final String name;
  final String description;
  final Map<String, String> files; // filename -> url
  final String encoderFile;
  final String decoderFile;
  final String tokensFile;
  final String joinerFile;
  final int sizeMb;

  const SttModelOption({
    required this.id,
    required this.name,
    required this.description,
    required this.files,
    required this.encoderFile,
    required this.decoderFile,
    required this.tokensFile,
    this.joinerFile = '',
    required this.sizeMb,
  });
}

class ModelService extends ChangeNotifier {
  // Available TTS voices
  static const List<TtsVoiceModel> availableTtsModels = [
    TtsVoiceModel(
      id: 'tr_TR-dfki-medium',
      name: 'DFKI Medium',
      description: 'Net, anlaşılır erkek sesi; önerilen (~65 MB)',
      archiveUrl: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-tr_TR-dfki-medium.tar.bz2',
      extractedDir: 'vits-piper-tr_TR-dfki-medium',
      onnxFile: 'tr_TR-dfki-medium.onnx',
      sizeMb: 65,
    ),
    TtsVoiceModel(
      id: 'tr_TR-fettah-medium',
      name: 'Fettah Medium',
      description: 'Daha ince ve sıcak ses (~65 MB)',
      archiveUrl: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-tr_TR-fettah-medium.tar.bz2',
      extractedDir: 'vits-piper-tr_TR-fettah-medium',
      onnxFile: 'tr_TR-fettah-medium.onnx',
      sizeMb: 65,
    ),
    TtsVoiceModel(
      id: 'tr_TR-ilkiz-medium',
      name: 'İlkız Medium',
      description: 'Açık ve yumuşak kadın sesi (~70 MB)',
      archiveUrl: '',
      extractedDir: 'piper-tr_TR-ilkiz-medium',
      onnxFile: 'ilkiz.onnx',
      sizeMb: 70,
      onnxUrl: 'https://huggingface.co/ilkeraktuna/piper-tts-tr-ilkiz-medium/resolve/main/ilkiz.onnx',
      configUrl: 'https://huggingface.co/ilkeraktuna/piper-tts-tr-ilkiz-medium/resolve/main/ilkiz.onnx.json',
    ),
    TtsVoiceModel(
      id: 'tr_TR-kokoro-emre',
      name: 'Kokoro Emre',
      description: 'Canlı, genç erkek sesi (~115 MB)',
      archiveUrl: '',
      extractedDir: 'kokoro-tr',
      onnxFile: 'model.onnx',
      sizeMb: 115,
      engine: 'kokoro',
      speakerId: 1,
      onnxUrl: 'https://huggingface.co/empiriolabsai/kokoro-turkish/resolve/main/onnx/model_quantized.onnx',
      configUrl: 'https://huggingface.co/empiriolabsai/kokoro-turkish/resolve/main/config.json',
      voiceUrls: [
        'https://huggingface.co/empiriolabsai/kokoro-turkish/resolve/main/voices/elif.bin',
        'https://huggingface.co/empiriolabsai/kokoro-turkish/resolve/main/voices/emre.bin',
      ],
    ),
    TtsVoiceModel(
      id: 'tr_TR-kokoro-elif',
      name: 'Kokoro Elif',
      description: 'Canlı kadın sesi (Kokoro Emre ile aynı model)',
      archiveUrl: '',
      extractedDir: 'kokoro-tr',
      onnxFile: 'model.onnx',
      sizeMb: 115,
      isVirtual: true,
      baseModelId: 'tr_TR-kokoro-emre',
      engine: 'kokoro',
      speakerId: 0,
    ),
    TtsVoiceModel(
      id: 'tr_TR-okur',
      name: 'Okur',
      description: 'Doğal, sakin erkek sesi (~23 MB). Okur, Ahmet Hakan Beşel, CC BY 4.0',
      archiveUrl: '',
      extractedDir: 'okur-tts',
      onnxFile: 'text.onnx',
      sizeMb: 23,
      engine: 'okur',
      files: {
        'text.onnx': 'https://huggingface.co/ahakan/okur-tts/resolve/main/onnx/text.6a21984ac693.onnx',
        'sample.onnx': 'https://huggingface.co/ahakan/okur-tts/resolve/main/onnx/sample.3c2a91ee5faa.onnx',
        'decoder.onnx': 'https://huggingface.co/ahakan/okur-tts/resolve/main/onnx/decoder.8f42fa31155e.onnx',
      },
    ),
    TtsVoiceModel(
      id: 'tr_TR-ema-lightning',
      name: 'EMA Lightning',
      description: 'Akıcı, net kadın sesi (~35 MB). EMA Lightning, Canberk Aslan, Apache-2.0',
      archiveUrl: '',
      extractedDir: 'ema-lightning',
      onnxFile: 'text.onnx',
      sizeMb: 35,
      engine: 'ema',
      files: {
        'text.onnx': 'https://huggingface.co/spaces/mrfakename/ema-lightning-webgpu/resolve/main/onnx/text.onnx',
        'sound.onnx': 'https://huggingface.co/spaces/mrfakename/ema-lightning-webgpu/resolve/main/onnx/sound.onnx',
        'decoder.onnx': 'https://huggingface.co/spaces/mrfakename/ema-lightning-webgpu/resolve/main/onnx/decoder.onnx',
      },
    ),
    TtsVoiceModel(
      id: 'tr_TR-ahenk-cep',
      name: 'Ahenk Cep',
      description: 'Sıcak kadın sesi (~18 MB). Ahenk Cep, Özgür Güler, CC BY 4.0',
      archiveUrl: '',
      extractedDir: 'ahenk-cep',
      onnxFile: 'text.onnx',
      sizeMb: 18,
      engine: 'ahenk',
      files: {
        'text.onnx': 'https://huggingface.co/ozgurguler/ahenk-cep-tr/resolve/main/onnx/text.f16.onnx',
        'cond.onnx': 'https://huggingface.co/ozgurguler/ahenk-cep-tr/resolve/main/onnx/cond.f16.onnx',
        'step.onnx': 'https://huggingface.co/ozgurguler/ahenk-cep-tr/resolve/main/onnx/step.f16.onnx',
        'decoder.onnx': 'https://huggingface.co/ozgurguler/ahenk-cep-tr/resolve/main/onnx/decoder.f16.onnx',
      },
    ),
    TtsVoiceModel(
      id: 'tr_TR-ahenk-cep-neseli',
      name: 'Ahenk Cep Neşeli',
      description: 'Ahenk Cep sesi, neşeli söyleyişle (aynı model)',
      archiveUrl: '',
      extractedDir: 'ahenk-cep',
      onnxFile: 'text.onnx',
      sizeMb: 18,
      isVirtual: true,
      baseModelId: 'tr_TR-ahenk-cep',
      engine: 'ahenk',
      speakerId: 3,
    ),
    TtsVoiceModel(
      id: 'tr_TR-ahenk-cep-sakin',
      name: 'Ahenk Cep Sakin',
      description: 'Ahenk Cep sesi, sakin söyleyişle (aynı model)',
      archiveUrl: '',
      extractedDir: 'ahenk-cep',
      onnxFile: 'text.onnx',
      sizeMb: 18,
      isVirtual: true,
      baseModelId: 'tr_TR-ahenk-cep',
      engine: 'ahenk',
      speakerId: 2,
    ),
    TtsVoiceModel(
      id: 'tr_TR-tiny-voca',
      name: 'Tiny-Voca Kadın',
      description: 'Küçük ve hızlı kadın sesi (~21 MB). Tiny-Voca Turkish, oddadmix, Apache-2.0',
      archiveUrl: '',
      extractedDir: 'tiny-voca',
      onnxFile: 'model.onnx',
      sizeMb: 21,
      engine: 'tinyvoca',
      speakerId: 1,
      files: {
        'model.onnx': 'https://huggingface.co/oddadmix/tiny-voca-turkish/resolve/main/onnx/model.onnx',
      },
    ),
    TtsVoiceModel(
      id: 'tr_TR-tiny-voca-erkek',
      name: 'Tiny-Voca Erkek',
      description: 'Tiny-Voca erkek sesi (aynı model)',
      archiveUrl: '',
      extractedDir: 'tiny-voca',
      onnxFile: 'model.onnx',
      sizeMb: 21,
      isVirtual: true,
      baseModelId: 'tr_TR-tiny-voca',
      engine: 'tinyvoca',
      speakerId: 0,
    ),
    TtsVoiceModel(
      id: 'tr_TR-fahrettin-medium',
      name: 'Fahrettin Medium',
      description: 'Kalın erkek sesi (~65 MB)',
      archiveUrl: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-tr_TR-fahrettin-medium.tar.bz2',
      extractedDir: 'vits-piper-tr_TR-fahrettin-medium',
      onnxFile: 'tr_TR-fahrettin-medium.onnx',
      sizeMb: 65,
    ),
    TtsVoiceModel(
      id: 'tr_TR-robotik',
      name: 'Robotik Ses',
      description: 'Robotik efektli ses (DFKI modeli gerekli)',
      archiveUrl: 'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-tr_TR-dfki-medium.tar.bz2',
      extractedDir: 'vits-piper-tr_TR-dfki-medium',
      onnxFile: 'tr_TR-dfki-medium.onnx',
      sizeMb: 0,
      isVirtual: true,
      baseModelId: 'tr_TR-dfki-medium',
    ),
  ];

  // Available STT models
  static const List<SttModelOption> availableSttModels = [
    SttModelOption(
      id: 'whisper-tiny',
      name: 'Whisper Tiny',
      description: 'Hızlı ama daha az doğru (~100 MB)',
      files: {
        'tiny-encoder.int8.onnx': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-encoder.int8.onnx',
        'tiny-decoder.int8.onnx': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-decoder.int8.onnx',
        'tiny-tokens.txt': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-tiny/resolve/main/tiny-tokens.txt',
      },
      encoderFile: 'tiny-encoder.int8.onnx',
      decoderFile: 'tiny-decoder.int8.onnx',
      tokensFile: 'tiny-tokens.txt',
      sizeMb: 100,
    ),
    SttModelOption(
      id: 'whisper-base',
      name: 'Whisper Base',
      description: 'Daha iyi Türkçe anlama (~190 MB)',
      files: {
        'base-encoder.int8.onnx': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-base/resolve/main/base-encoder.int8.onnx',
        'base-decoder.int8.onnx': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-base/resolve/main/base-decoder.int8.onnx',
        'base-tokens.txt': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-base/resolve/main/base-tokens.txt',
      },
      encoderFile: 'base-encoder.int8.onnx',
      decoderFile: 'base-decoder.int8.onnx',
      tokensFile: 'base-tokens.txt',
      sizeMb: 190,
    ),
    SttModelOption(
      id: 'whisper-small',
      name: 'Whisper Small',
      description: 'İyi Türkçe anlama, orta hız (~540 MB). Tabletler için önerilir.',
      files: {
        'small-encoder.int8.onnx': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-small/resolve/main/small-encoder.int8.onnx',
        'small-decoder.int8.onnx': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-small/resolve/main/small-decoder.int8.onnx',
        'small-tokens.txt': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-small/resolve/main/small-tokens.txt',
      },
      encoderFile: 'small-encoder.int8.onnx',
      decoderFile: 'small-decoder.int8.onnx',
      tokensFile: 'small-tokens.txt',
      sizeMb: 540,
    ),
    SttModelOption(
      id: 'whisper-turbo',
      name: 'Whisper Turbo',
      description: 'En iyi Türkçe anlama; gürültüde ve çocuk sesinde daha sağlam (~1 GB; bilgisayarda en az 4 GB, tablette en az 6 GB bellek)',
      files: {
        'turbo-encoder.int8.onnx': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-turbo/resolve/main/turbo-encoder.int8.onnx',
        'turbo-decoder.int8.onnx': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-turbo/resolve/main/turbo-decoder.int8.onnx',
        'turbo-tokens.txt': 'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-turbo/resolve/main/turbo-tokens.txt',
      },
      encoderFile: 'turbo-encoder.int8.onnx',
      decoderFile: 'turbo-decoder.int8.onnx',
      tokensFile: 'turbo-tokens.txt',
      sizeMb: 1040,
    ),
  ];

  /// Seda: Whisper olmayan, hafif, akışlı Türkçe model (Zipformer, ~73 MB, ~170 MB bellek).
  /// Zayıf tabletlerde, Android ses tanıma yoksa ya da internetsiz kalınca kullanılır.
  /// Kaynak: huggingface.co/atasoglu/seda-v0.1 (ses modeli Apache-2.0).
  static const SttModelOption sedaModel = SttModelOption(
    id: 'seda-v0.1',
    name: 'Seda (hafif)',
    description: 'Whisper olmayan hafif Türkçe model; zayıf tabletler için (~73 MB)',
    files: {
      'encoder.int8.onnx': 'https://huggingface.co/atasoglu/seda-v0.1/resolve/main/encoder.int8.onnx',
      'decoder.onnx': 'https://huggingface.co/atasoglu/seda-v0.1/resolve/main/decoder.onnx',
      'joiner.int8.onnx': 'https://huggingface.co/atasoglu/seda-v0.1/resolve/main/joiner.int8.onnx',
      'tokens.txt': 'https://huggingface.co/atasoglu/seda-v0.1/resolve/main/tokens.txt',
    },
    encoderFile: 'encoder.int8.onnx',
    decoderFile: 'decoder.onnx',
    tokensFile: 'tokens.txt',
    joinerFile: 'joiner.int8.onnx',
    sizeMb: 73,
  );

  /// Bu cihaz zayıf bir Android tablet mi (Seda da indirilsin mi)?
  static bool get wantsSeda {
    if (kIsWeb || !Platform.isAndroid) return false;
    final ram = deviceRamMb();
    return ram == null || ram < turboMinRamMbMobile;
  }

  String get sedaDir => '$_modelsPath${Platform.pathSeparator}stt-${sedaModel.id}';
  bool get isSedaReady => isSttModelDownloaded(sedaModel);

  /// Seda modelini indirir (yönetim ekranından ya da kurulumda zayıf tabletlerde).
  Future<bool> downloadSeda() async {
    if (isSedaReady) return true;
    _isDownloading = true;
    _statusMessage = '${sedaModel.name} indiriliyor...';
    notifyListeners();
    try {
      await Directory(_modelsPath).create(recursive: true);
      await _downloadSttModel(sedaModel);
      _statusMessage = '${sedaModel.name} hazır!';
      return true;
    } catch (e) {
      _statusMessage = 'Hata: $e';
      return false;
    } finally {
      _isDownloading = false;
      _currentProgress = null;
      notifyListeners();
    }
  }

  String _modelsPath = '';
  String get modelsPath => _modelsPath;

  /// Kurulumda önerilen konuşma sesi (DFKI: denemelerde en anlaşılır çıkan ses).
  static const String recommendedTtsId = 'tr_TR-dfki-medium';

  /// En iyi ses tanıma (belleği yeten cihazlarda önerilir).
  static const String bestSttId = 'whisper-turbo';

  /// Belleği az cihazlar için ses tanıma.
  static const String lightSttId = 'whisper-small';

  /// Turbo için gereken en az toplam bellek (MB). "4 GB" bilgisayarlar ~3.6 GB gösterir.
  static const int turboMinRamMb = 3300;

  /// Tablet ve telefonlarda Turbo için gereken en az toplam bellek (MB). Turbo açılırken
  /// ~1,5 GB yer kaplar; 4 GB'lık tabletlerde Android uygulamayı kapatabiliyor. "6 GB"
  /// cihazlar ~5,6 GB gösterir.
  static const int turboMinRamMbMobile = 5500;

  static const List<String> ttsPreference = [
    'tr_TR-dfki-medium',
    'tr_TR-kokoro-emre',
    'tr_TR-fettah-medium',
    'tr_TR-kokoro-elif',
    'tr_TR-okur',
    'tr_TR-ilkiz-medium',
    'tr_TR-ema-lightning',
    'tr_TR-ahenk-cep',
    'tr_TR-ahenk-cep-neseli',
    'tr_TR-ahenk-cep-sakin',
    'tr_TR-tiny-voca',
    'tr_TR-tiny-voca-erkek',
    'tr_TR-fahrettin-medium',
    'tr_TR-robotik',
  ];
  static const List<String> sttPreference = ['whisper-turbo', 'whisper-small', 'whisper-base', 'whisper-tiny'];

  /// Cihazın toplam belleği (MB). Okunamazsa null.
  static int? deviceRamMb() {
    try {
      if (Platform.isAndroid || Platform.isLinux) {
        final line = File('/proc/meminfo')
            .readAsLinesSync()
            .firstWhere((l) => l.startsWith('MemTotal'), orElse: () => '');
        final kb = int.tryParse(RegExp(r'(\d+)').firstMatch(line)?.group(1) ?? '');
        return kb == null ? null : kb ~/ 1024;
      }
    } catch (_) {}
    return null;
  }

  /// Bu cihaz için önerilen ses tanıma modeli.
  static String recommendedSttFor(int? ramMb, {bool mobile = false}) {
    if (ramMb == null) return mobile ? lightSttId : bestSttId;
    return ramMb >= (mobile ? turboMinRamMbMobile : turboMinRamMb) ? bestSttId : lightSttId;
  }

  static String? _recommendedSttCache;
  static String get recommendedSttId => _recommendedSttCache ??=
      recommendedSttFor(deviceRamMb(), mobile: Platform.isAndroid || Platform.isIOS);

  // Active model IDs
  String _activeTtsId = recommendedTtsId;
  String _activeSttId = recommendedSttId;

  /// Önerilen modeller değişince bir kez sorulsun diye sürüm numarası.
  static const int defaultsVersion = 3;

  /// Seçim değişince çağrılır (seçimi kalıcı kaydetmek için).
  void Function(String ttsId, String sttId)? onSelectionChanged;

  String get activeTtsId => _activeTtsId;
  String get activeSttId => _activeSttId;

  TtsVoiceModel get activeTtsModel =>
      availableTtsModels.firstWhere((m) => m.id == _activeTtsId, orElse: () => availableTtsModels.first);
  SttModelOption get activeSttModel =>
      availableSttModels.firstWhere((m) => m.id == _activeSttId, orElse: () => availableSttModels.first);

  String get ttsModelDir => '$_modelsPath${Platform.pathSeparator}${activeTtsModel.extractedDir}';
  String get sttModelDir => '$_modelsPath${Platform.pathSeparator}stt-$_activeSttId';
  String get espeakDataDir => '$ttsModelDir${Platform.pathSeparator}espeak-ng-data';
  String get ttsModelFile => '$ttsModelDir${Platform.pathSeparator}${activeTtsModel.onnxFile}';

  /// Konuşma motoruna verilecek yol: harf okuyan seslerde model klasörü, ötekilerde model dosyası.
  String get ttsModelPath => activeTtsModel.isLetterVoice ? ttsModelDir : ttsModelFile;
  String get ttsTokensFile => '$ttsModelDir${Platform.pathSeparator}tokens.txt';
  String get ttsVoicesFile => '$ttsModelDir${Platform.pathSeparator}voices.bin';

  String sttEncoderFile(SttModelOption m) => '$_modelsPath${Platform.pathSeparator}stt-${m.id}${Platform.pathSeparator}${m.encoderFile}';
  String sttDecoderFile(SttModelOption m) => '$_modelsPath${Platform.pathSeparator}stt-${m.id}${Platform.pathSeparator}${m.decoderFile}';
  String sttTokensFileFor(SttModelOption m) => '$_modelsPath${Platform.pathSeparator}stt-${m.id}${Platform.pathSeparator}${m.tokensFile}';

  bool _isDownloading = false;
  bool get isDownloading => _isDownloading;

  ModelDownloadProgress? _currentProgress;
  ModelDownloadProgress? get currentProgress => _currentProgress;

  String _statusMessage = '';
  String get statusMessage => _statusMessage;

  Future<void> init() async {
    final docsDir = await getApplicationDocumentsDirectory();
    _modelsPath = '${docsDir.path}${Platform.pathSeparator}BotDers${Platform.pathSeparator}models';
  }

  void setActiveTts(String id) {
    if (!availableTtsModels.any((m) => m.id == id)) return;
    _activeTtsId = id;
    onSelectionChanged?.call(_activeTtsId, _activeSttId);
    notifyListeners();
  }

  void setActiveStt(String id) {
    if (!availableSttModels.any((m) => m.id == id)) return;
    _activeSttId = id;
    onSelectionChanged?.call(_activeTtsId, _activeSttId);
    notifyListeners();
  }

  /// Kaydedilmiş seçimi geri yükler. Seçili model silinmiş ya da hiç indirilmemişse
  /// indirilmiş olanlardan en iyisini kendiliğinden etkinleştirir; böylece model yüklüyken
  /// uygulama sessiz kalmaz ve kurulum ekranı boşuna açılmaz.
  /// Bu cihazda açılırken uygulamayı kapatan ses tanıma modelleri. Kendiliğinden seçilmezler;
  /// ayarlardan elle seçilebilirler.
  Set<String> avoidStt = {};

  void restoreSelection({String? ttsId, String? sttId}) {
    if (ttsId != null && availableTtsModels.any((m) => m.id == ttsId)) _activeTtsId = ttsId;
    if (sttId != null && availableSttModels.any((m) => m.id == sttId)) _activeSttId = sttId;
    final before = '$_activeTtsId|$_activeSttId';
    _activeTtsId = pickUsableId(
      current: _activeTtsId,
      recommended: recommendedTtsId,
      preference: ttsPreference,
      isDownloaded: (id) => isTtsModelDownloaded(availableTtsModels.firstWhere((m) => m.id == id)),
    );
    _activeSttId = pickUsableId(
      current: _activeSttId,
      recommended: avoidStt.contains(recommendedSttId) ? lightSttId : recommendedSttId,
      preference: sttPreference,
      isDownloaded: (id) =>
          !avoidStt.contains(id) && isSttModelDownloaded(availableSttModels.firstWhere((m) => m.id == id)),
    );
    if ('$_activeTtsId|$_activeSttId' != before) onSelectionChanged?.call(_activeTtsId, _activeSttId);
  }

  /// Seçili model indirilmişse onu, değilse tercih sırasındaki ilk indirilmiş modeli,
  /// hiçbiri yoksa önerilen modeli (kurulumda indirilecek olanı) döndürür.
  static String pickUsableId({
    required String current,
    required String recommended,
    required List<String> preference,
    required bool Function(String id) isDownloaded,
  }) {
    if (isDownloaded(current)) return current;
    for (final id in preference) {
      if (isDownloaded(id)) return id;
    }
    return recommended;
  }

  bool isTtsModelDownloaded(TtsVoiceModel model) {
    if (model.isVirtual && model.baseModelId != null) {
      // Virtual model is "downloaded" if its base model is downloaded
      final base = availableTtsModels.where((m) => m.id == model.baseModelId).firstOrNull;
      if (base != null) return isTtsModelDownloaded(base);
      return false;
    }
    final dir = '$_modelsPath${Platform.pathSeparator}${model.extractedDir}';
    if (model.isLetterVoice) {
      return model.files.keys.every((f) {
        final file = File('$dir${Platform.pathSeparator}$f');
        return file.existsSync() && file.lengthSync() > 0;
      });
    }
    final onnx = File('$dir${Platform.pathSeparator}${model.onnxFile}');
    final tokens = File('$dir${Platform.pathSeparator}tokens.txt');
    final espeak = Directory('$dir${Platform.pathSeparator}espeak-ng-data');
    if (model.isKokoro && !File('$dir${Platform.pathSeparator}voices.bin').existsSync()) return false;
    return onnx.existsSync() && tokens.existsSync() && espeak.existsSync();
  }

  bool get isRoboticVoice => _activeTtsId == 'tr_TR-robotik';

  bool isSttModelDownloaded(SttModelOption model) {
    final dir = '$_modelsPath${Platform.pathSeparator}stt-${model.id}';
    return model.files.keys.every((f) => File('$dir${Platform.pathSeparator}$f').existsSync());
  }

  bool get isTtsModelReady => isTtsModelDownloaded(activeTtsModel);
  bool get isSttModelReady => isSttModelDownloaded(activeSttModel);
  bool get areModelsReady => isTtsModelReady && isSttModelReady;

  Future<bool> downloadAllModels() async {
    _isDownloading = true;
    notifyListeners();

    try {
      await Directory(_modelsPath).create(recursive: true);

      // Download active TTS
      if (!isTtsModelReady) {
        _statusMessage = 'TTS modeli indiriliyor...';
        notifyListeners();
        await _downloadAndExtractTts(activeTtsModel);
      }

      // Download active STT
      if (!isSttModelReady) {
        _statusMessage = 'Ses tanıma modeli indiriliyor...';
        notifyListeners();
        try {
          await _downloadSttModel(activeSttModel);
        } catch (e) {
          // En büyük model inmezse (yer, bağlantı) daha küçüğüyle devam et; robot dilsiz kalmasın.
          if (_activeSttId != lightSttId) {
            debugPrint('$_activeSttId indirilemedi ($e); $lightSttId deneniyor');
            _statusMessage = 'Büyük model inmedi, ${availableSttModels.firstWhere((m) => m.id == lightSttId).name} kuruluyor...';
            _activeSttId = lightSttId;
            notifyListeners();
            await _downloadSttModel(activeSttModel);
          } else {
            rethrow;
          }
        }
      }

      // Zayıf tablette hafif Seda modeli de iner (Android ses tanıma yoksa ya da internet
      // yokken kullanılır). İnmezse kurulum yine biter.
      if (wantsSeda && !isSedaReady) {
        _statusMessage = 'Hafif ses tanıma modeli indiriliyor...';
        notifyListeners();
        try {
          await _downloadSttModel(sedaModel);
        } catch (e) {
          debugPrint('Seda indirilemedi: $e');
        }
      }

      onSelectionChanged?.call(_activeTtsId, _activeSttId);
      _statusMessage = 'Tüm modeller hazır!';
      _isDownloading = false;
      _currentProgress = null;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Model download error: $e');
      _statusMessage = 'İndirme hatası: $e';
      _isDownloading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> downloadTtsModel(TtsVoiceModel model) async {
    _isDownloading = true;
    _statusMessage = '${model.name} indiriliyor...';
    notifyListeners();
    try {
      await Directory(_modelsPath).create(recursive: true);
      await _downloadAndExtractTts(model);
      setActiveTts(model.id); // indirilen ses kendiliğinden etkin olur
      _statusMessage = '${model.name} hazır!';
      _isDownloading = false;
      _currentProgress = null;
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'Hata: $e';
      _isDownloading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> downloadSttModelOption(SttModelOption model) async {
    _isDownloading = true;
    _statusMessage = '${model.name} indiriliyor...';
    notifyListeners();
    try {
      await Directory(_modelsPath).create(recursive: true);
      await _downloadSttModel(model);
      setActiveStt(model.id); // indirilen ses tanıma kendiliğinden etkin olur
      _statusMessage = '${model.name} hazır!';
      _isDownloading = false;
      _currentProgress = null;
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'Hata: $e';
      _isDownloading = false;
      notifyListeners();
      return false;
    }
  }

  /// Piper sesleri için ortak telaffuz verisi (eSpeak NG).
  static const String espeakDataUrl =
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/espeak-ng-data.tar.bz2';

  Future<void> _downloadRawPiper(TtsVoiceModel model) async {
    final sep = Platform.pathSeparator;
    final dir = '$_modelsPath$sep${model.extractedDir}';
    await Directory(dir).create(recursive: true);
    final onnx = File('$dir$sep${model.onnxFile}');
    final config = File('$dir$sep${model.onnxFile}.json');
    await _downloadFile(url: model.onnxUrl!, savePath: onnx.path, modelName: 'TTS', fileName: model.onnxFile);
    await _downloadFile(url: model.configUrl!, savePath: config.path, modelName: 'TTS', fileName: '${model.onnxFile}.json');

    _currentProgress = ModelDownloadProgress(
      modelName: 'TTS', fileName: 'Ses hazırlanıyor...',
      bytesReceived: 0, totalBytes: 0, isExtracting: true,
    );
    notifyListeners();
    await PiperPatch.apply(onnx: onnx, config: config, tokensOut: File('$dir${sep}tokens.txt'));
    await _ensureEspeak(model, dir);
  }

  /// Türkçe Kokoro modelini (Hugging Face) indirir ve sherpa-onnx'e uygun hale getirir.
  Future<void> _downloadKokoro(TtsVoiceModel model) async {
    final sep = Platform.pathSeparator;
    final dir = '$_modelsPath$sep${model.extractedDir}';
    await Directory(dir).create(recursive: true);
    final onnx = File('$dir$sep${model.onnxFile}');
    final config = File('$dir${sep}config.json');
    await _downloadFile(url: model.onnxUrl!, savePath: onnx.path, modelName: 'TTS', fileName: model.onnxFile);
    await _downloadFile(url: model.configUrl!, savePath: config.path, modelName: 'TTS', fileName: 'config.json');
    final voices = <File>[];
    for (final url in model.voiceUrls) {
      final name = url.split('/').last;
      final f = File('$dir$sep$name');
      await _downloadFile(url: url, savePath: f.path, modelName: 'TTS', fileName: name);
      voices.add(f);
    }
    _currentProgress = ModelDownloadProgress(
      modelName: 'TTS', fileName: 'Ses hazırlanıyor...',
      bytesReceived: 0, totalBytes: 0, isExtracting: true,
    );
    notifyListeners();
    await KokoroPatch.apply(
      onnx: onnx,
      config: config,
      voices: voices,
      voicesOut: File('$dir${sep}voices.bin'),
      tokensOut: File('$dir${sep}tokens.txt'),
    );
    for (final f in voices) {
      try { await f.delete(); } catch (_) {}
    }
    await _ensureEspeak(model, dir);
  }

  /// Sesin klasöründe telaffuz verisi yoksa başka bir sesten kopyalar ya da indirir.
  Future<void> _ensureEspeak(TtsVoiceModel model, String dir) async {
    final sep = Platform.pathSeparator;
    final espeak = Directory('$dir${sep}espeak-ng-data');
    if (espeak.existsSync() && espeak.listSync().isNotEmpty) return;
    // Başka bir Piper sesi kuruluysa onun verisini kopyala, yoksa indir.
    for (final other in availableTtsModels) {
      if (other.extractedDir == model.extractedDir || other.isVirtual) continue;
      final src = Directory('$_modelsPath$sep${other.extractedDir}${sep}espeak-ng-data');
      if (src.existsSync() && src.listSync().isNotEmpty) {
        await _copyDir(src, espeak);
        return;
      }
    }
    final archivePath = '$_modelsPath${sep}espeak-ng-data.tar.bz2';
    await _downloadFile(url: espeakDataUrl, savePath: archivePath, modelName: 'TTS', fileName: 'espeak-ng-data.tar.bz2');
    _currentProgress = ModelDownloadProgress(
      modelName: 'TTS', fileName: 'Arşiv çıkartılıyor...',
      bytesReceived: 0, totalBytes: 0, isExtracting: true,
    );
    notifyListeners();
    await _extractTarBz2(archivePath, dir);
    try { await File(archivePath).delete(); } catch (_) {}
  }

  Future<void> _copyDir(Directory src, Directory dst) async {
    await dst.create(recursive: true);
    await for (final e in src.list(recursive: true)) {
      final rel = e.path.substring(src.path.length);
      if (e is File) {
        final out = File('${dst.path}$rel');
        await out.parent.create(recursive: true);
        await e.copy(out.path);
      } else if (e is Directory) {
        await Directory('${dst.path}$rel').create(recursive: true);
      }
    }
  }

  Future<void> _downloadAndExtractTts(TtsVoiceModel model) async {
    if (model.isVirtual && model.baseModelId != null) {
      final base = availableTtsModels.where((m) => m.id == model.baseModelId).firstOrNull;
      if (base != null) model = base;
    }
    if (model.isKokoro) {
      if (isTtsModelDownloaded(model)) return;
      await _downloadKokoro(model);
      return;
    }
    if (model.isLetterVoice) {
      final sep = Platform.pathSeparator;
      final dir = '$_modelsPath$sep${model.extractedDir}';
      await Directory(dir).create(recursive: true);
      for (final e in model.files.entries) {
        await _downloadFile(url: e.value, savePath: '$dir$sep${e.key}', modelName: 'TTS', fileName: e.key);
      }
      return;
    }
    if (model.isRawPiper) {
      if (isTtsModelDownloaded(model)) return;
      await _downloadRawPiper(model);
      return;
    }
    final archivePath = '$_modelsPath${Platform.pathSeparator}${model.id}.tar.bz2';
    final archiveFile = File(archivePath);

    if (isTtsModelDownloaded(model)) {
      debugPrint('TTS model ${model.id} already extracted');
      return;
    }

    if (!archiveFile.existsSync() || archiveFile.lengthSync() < 1000) {
      await _downloadFile(
        url: model.archiveUrl,
        savePath: archivePath,
        modelName: 'TTS',
        fileName: '${model.id}.tar.bz2',
      );
    }

    _currentProgress = ModelDownloadProgress(
      modelName: 'TTS', fileName: 'Arşiv çıkartılıyor...',
      bytesReceived: 0, totalBytes: 0, isExtracting: true,
    );
    notifyListeners();

    // Cross-platform archive extraction using Dart archive package
    await _extractTarBz2(archivePath, _modelsPath);

    try { await archiveFile.delete(); } catch (_) {}
  }

  Future<void> _downloadSttModel(SttModelOption model) async {
    final dir = '$_modelsPath${Platform.pathSeparator}stt-${model.id}';
    await Directory(dir).create(recursive: true);

    for (final entry in model.files.entries) {
      await _downloadFile(
        url: entry.value,
        savePath: '$dir${Platform.pathSeparator}${entry.key}',
        modelName: 'STT',
        fileName: entry.key,
      );
    }
  }

  Future<void> _downloadFile({
    required String url,
    required String savePath,
    required String modelName,
    required String fileName,
  }) async {
    final file = File(savePath);
    if (file.existsSync() && file.lengthSync() > 0) {
      debugPrint('Skipping $fileName - already exists');
      return;
    }

    debugPrint('Downloading $fileName from $url');

    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();

      if (response.statusCode == 302 || response.statusCode == 301) {
        final redirectUrl = response.headers.value('location');
        if (redirectUrl != null) {
          await response.drain<void>();
          final redirectRequest = await client.getUrl(Uri.parse(redirectUrl));
          final redirectResponse = await redirectRequest.close();
          await _saveResponse(redirectResponse, file, modelName, fileName);
          return;
        }
      }

      if (response.statusCode != 200) {
        await response.drain<void>();
        throw Exception('HTTP ${response.statusCode} for $fileName');
      }

      await _saveResponse(response, file, modelName, fileName);
    } finally {
      client.close();
    }
  }

  Future<void> _saveResponse(
    HttpClientResponse response,
    File file,
    String modelName,
    String fileName,
  ) async {
    final totalBytes = response.contentLength;
    var bytesReceived = 0;

    // Önce geçici dosyaya yaz, tamamı inince adını değiştir: yarım kalan indirme
    // "kurulu" sanılıp bozuk modelle robotun hiç duymamasına yol açmasın.
    final part = File('${file.path}.part');
    final sink = part.openWrite();
    // addStream ağdan okumayı diskin yazma hızına göre bekletir; ağ diskten hızlıysa
    // indirilen parçalar bellekte birikip büyük modelde uygulamayı çökertmesin.
    // İlerleme ekranı da saniyede en fazla birkaç kez yenilenir.
    var lastNotify = DateTime.fromMillisecondsSinceEpoch(0);
    void report({bool force = false}) {
      final now = DateTime.now();
      if (!force && now.difference(lastNotify) < const Duration(milliseconds: 250)) return;
      lastNotify = now;
      _currentProgress = ModelDownloadProgress(
        modelName: modelName,
        fileName: fileName,
        bytesReceived: bytesReceived,
        totalBytes: totalBytes,
      );
      notifyListeners();
    }

    try {
      await sink.addStream(response.map((chunk) {
        bytesReceived += chunk.length;
        report();
        return chunk;
      }));
      report(force: true);
    } finally {
      await sink.close();
    }
    if (totalBytes > 0 && bytesReceived != totalBytes) {
      try {
        await part.delete();
      } catch (_) {}
      throw Exception('$fileName eksik indi ($bytesReceived / $totalBytes bayt)');
    }
    if (file.existsSync()) await file.delete();
    await part.rename(file.path);

    debugPrint('Downloaded $fileName (${(bytesReceived / 1024 / 1024).toStringAsFixed(1)} MB)');
  }

  Future<void> _extractTarBz2(String archivePath, String outputDir) async {
    final bytes = await File(archivePath).readAsBytes();
    // Decompress bz2, then decode tar
    final decompressed = BZip2Decoder().decodeBytes(bytes);
    final archive = TarDecoder().decodeBytes(decompressed);

    for (final file in archive.files) {
      final filePath = '$outputDir${Platform.pathSeparator}${file.name}';
      if (file.isFile) {
        final outFile = File(filePath);
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(file.content as List<int>);
      } else {
        await Directory(filePath).create(recursive: true);
      }
    }
    debugPrint('Extracted ${archive.files.length} files from archive');
  }

  Future<void> deleteModels() async {
    try {
      final modelsDir = Directory(_modelsPath);
      if (modelsDir.existsSync()) {
        await modelsDir.delete(recursive: true);
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Delete models error: $e');
    }
  }
}
