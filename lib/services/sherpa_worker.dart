import 'dart:async';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'ema_tts.dart';
import 'tiny_voca.dart';

/// Ses modellerine giden yollar ve ayarlar. Hem ana iş parçacığında hem de arka plandaki
/// işçide aynı yapılandırma kullanılır.
class SherpaPaths {
  final bool withTts;
  final String ttsModel;
  final String ttsTokens;
  final String espeakDir;
  final double lengthScale;

  /// Konuşma motoru: 'vits' (Piper), 'kokoro' ya da harf okuyan sesler için 'ema', 'okur', 'ahenk'.
  /// Harf okuyan seslerde [ttsModel] model klasörüdür.
  final String ttsEngine;

  /// Kokoro'nun ses (stil) dosyası.
  final String ttsVoices;

  /// Çok sesli modelde konuşmacı numarası.
  final int ttsSid;
  final bool withStt;
  final String sttEncoder;
  final String sttDecoder;
  final String sttTokens;

  /// 'whisper' ya da 'transducer' (Seda gibi akışlı Zipformer modelleri).
  final String sttKind;
  final String sttJoiner;

  /// Ses tanımanın kullanacağı işlemci çekirdeği sayısı.
  final int sttThreads;

  const SherpaPaths({
    required this.withTts,
    required this.ttsModel,
    required this.ttsTokens,
    required this.espeakDir,
    required this.lengthScale,
    this.ttsEngine = 'vits',
    this.ttsVoices = '',
    this.ttsSid = 0,
    required this.withStt,
    required this.sttEncoder,
    required this.sttDecoder,
    required this.sttTokens,
    this.sttKind = 'whisper',
    this.sttJoiner = '',
    this.sttThreads = 2,
  });

  Map<String, Object> toMap() => {
        'withTts': withTts,
        'ttsModel': ttsModel,
        'ttsTokens': ttsTokens,
        'espeakDir': espeakDir,
        'lengthScale': lengthScale,
        'ttsEngine': ttsEngine,
        'ttsVoices': ttsVoices,
        'ttsSid': ttsSid,
        'withStt': withStt,
        'sttEncoder': sttEncoder,
        'sttDecoder': sttDecoder,
        'sttTokens': sttTokens,
        'sttKind': sttKind,
        'sttJoiner': sttJoiner,
        'sttThreads': sttThreads,
      };

  factory SherpaPaths.fromMap(Map m) => SherpaPaths(
        withTts: m['withTts'] as bool,
        ttsModel: m['ttsModel'] as String,
        ttsTokens: m['ttsTokens'] as String,
        espeakDir: m['espeakDir'] as String,
        lengthScale: (m['lengthScale'] as num).toDouble(),
        ttsEngine: (m['ttsEngine'] as String?) ?? 'vits',
        ttsVoices: (m['ttsVoices'] as String?) ?? '',
        ttsSid: (m['ttsSid'] as int?) ?? 0,
        withStt: m['withStt'] as bool,
        sttEncoder: m['sttEncoder'] as String,
        sttDecoder: m['sttDecoder'] as String,
        sttTokens: m['sttTokens'] as String,
        sttKind: (m['sttKind'] as String?) ?? 'whisper',
        sttJoiner: (m['sttJoiner'] as String?) ?? '',
        sttThreads: (m['sttThreads'] as int?) ?? 2,
      );

  /// Seçili konuşma motorunu açar.
  TtsEngine createTts() {
    final ema = EmaVoiceFiles.kindOf(ttsEngine);
    if (ema != null) return EmaEngine(EmaTts.open(ttsModel, ema, style: ttsSid));
    if (ttsEngine == 'tinyvoca') return TinyVocaEngine(TinyVocaTts.open(ttsModel, voice: ttsSid));
    return SherpaEngine(_createSherpaTts(), ttsSid);
  }

  sherpa.OfflineTts _createSherpaTts() => sherpa.OfflineTts(sherpa.OfflineTtsConfig(
        model: ttsEngine == 'kokoro'
            ? sherpa.OfflineTtsModelConfig(
                kokoro: sherpa.OfflineTtsKokoroModelConfig(
                  model: ttsModel,
                  voices: ttsVoices,
                  tokens: ttsTokens,
                  dataDir: espeakDir,
                  lengthScale: lengthScale,
                ),
                numThreads: 2,
                debug: false,
                provider: 'cpu',
              )
            : sherpa.OfflineTtsModelConfig(
                vits: sherpa.OfflineTtsVitsModelConfig(
                  model: ttsModel,
                  tokens: ttsTokens,
                  dataDir: espeakDir,
                  lengthScale: lengthScale,
                ),
                numThreads: 2,
                debug: false,
                provider: 'cpu',
              ),
        maxNumSenetences: 2,
      ));

  SttDecoder createRecognizer() {
    if (sttKind == 'transducer') {
      return TransducerDecoder(sherpa.OnlineRecognizer(sherpa.OnlineRecognizerConfig(
        model: sherpa.OnlineModelConfig(
          transducer: sherpa.OnlineTransducerModelConfig(
            encoder: sttEncoder,
            decoder: sttDecoder,
            joiner: sttJoiner,
          ),
          tokens: sttTokens,
          numThreads: sttThreads,
          debug: false,
          provider: 'cpu',
        ),
        decodingMethod: 'modified_beam_search',
        maxActivePaths: 4,
        enableEndpoint: false,
      )));
    }
    return WhisperDecoder(sherpa.OfflineRecognizer(sherpa.OfflineRecognizerConfig(
      model: sherpa.OfflineModelConfig(
        whisper: sherpa.OfflineWhisperModelConfig(
          encoder: sttEncoder,
          decoder: sttDecoder,
          language: 'tr',
          task: 'transcribe',
        ),
        tokens: sttTokens,
        numThreads: sttThreads,
        debug: false,
        provider: 'cpu',
      ),
    )));
  }
}

/// Bir cümlenin sesini yazıya çeviren motor (Whisper ya da akışlı Zipformer).
abstract class SttDecoder {
  String recognize(Float32List samples, int sampleRate);
  void free();
}

class WhisperDecoder implements SttDecoder {
  final sherpa.OfflineRecognizer rec;
  WhisperDecoder(this.rec);

  @override
  String recognize(Float32List samples, int sampleRate) {
    final stream = rec.createStream();
    try {
      stream.acceptWaveform(samples: samples, sampleRate: sampleRate);
      rec.decode(stream);
      return rec.getResult(stream).text;
    } finally {
      stream.free();
    }
  }

  @override
  void free() => rec.free();
}

/// Akışlı Zipformer (Seda). Cümlenin tamamı verilir; sona kısa bir sessizlik eklenir ki
/// model son heceyi de çözsün.
class TransducerDecoder implements SttDecoder {
  final sherpa.OnlineRecognizer rec;
  TransducerDecoder(this.rec);

  @override
  String recognize(Float32List samples, int sampleRate) {
    final stream = rec.createStream();
    try {
      stream.acceptWaveform(samples: samples, sampleRate: sampleRate);
      stream.acceptWaveform(samples: Float32List(sampleRate * 6 ~/ 10), sampleRate: sampleRate);
      stream.inputFinished();
      while (rec.isReady(stream)) {
        rec.decode(stream);
      }
      return rec.getResult(stream).text.trim();
    } finally {
      stream.free();
    }
  }

  @override
  void free() => rec.free();
}

class TtsAudio {
  final Float32List samples;
  final int sampleRate;
  TtsAudio(this.samples, this.sampleRate);
}

/// Konuşma motorlarının ortak yüzü: sherpa (Piper, Kokoro) ya da harf okuyan EMA ailesi.
abstract class TtsEngine {
  TtsAudio generate(String text, double speed);
  void free();
}

class SherpaEngine implements TtsEngine {
  final sherpa.OfflineTts tts;
  final int sid;
  SherpaEngine(this.tts, this.sid);

  @override
  TtsAudio generate(String text, double speed) {
    final a = tts.generate(text: text, sid: sid, speed: speed);
    return TtsAudio(a.samples, a.sampleRate);
  }

  @override
  void free() => tts.free();
}

class EmaEngine implements TtsEngine {
  final EmaTts tts;
  EmaEngine(this.tts);

  @override
  TtsAudio generate(String text, double speed) => TtsAudio(tts.generate(text, speed: speed), EmaTts.sampleRate);

  @override
  void free() => tts.free();
}

class TinyVocaEngine implements TtsEngine {
  final TinyVocaTts tts;
  TinyVocaEngine(this.tts);

  @override
  TtsAudio generate(String text, double speed) => TtsAudio(tts.generate(text, speed: speed), TinyVocaTts.sampleRate);

  @override
  void free() => tts.free();
}

/// Ses sentezi ve ses tanımayı ayrı bir isolate'te çalıştırır.
/// Böylece model çalışırken robot yüzü donmaz, göz kırpma ve animasyonlar akmaya devam eder.
///
/// Konuşma (TTS) ve dinleme (STT) için ayrı işçiler açılır: uzun süren bir ses tanıma,
/// konuşmayı bekletmez. Her istek bir süre sınırıyla çalışır; işçi çöker, kapanır ya da
/// cevap vermezse [alive] false olur ve [VoiceService] işçiyi yeniden başlatır.
class SherpaWorker {
  Isolate? _isolate;
  SendPort? _send;
  final _pending = <int, Completer<Map>>{};
  int _nextId = 0;
  bool hasTts = false;
  bool hasStt = false;
  ReceivePort? _receive;
  ReceivePort? _exitPort;
  ReceivePort? _errorPort;

  /// İşçi çalışıyor ve son isteklerine cevap veriyor mu?
  bool alive = false;

  /// Art arda zaman aşımına uğrayan istek sayısı.
  int timeouts = 0;

  final String role;
  SherpaWorker(this.role);

  /// [role]: 'tts', 'stt' ya da 'both'.
  static Future<SherpaWorker?> start(SherpaPaths paths,
      {String role = 'both', Duration timeout = const Duration(seconds: 90)}) async {
    final w = SherpaWorker(role);
    final ok = await w._start(paths, timeout);
    if (!ok) {
      w.dispose();
      return null;
    }
    return w;
  }

  Future<bool> _start(SherpaPaths paths, Duration timeout) async {
    final receive = ReceivePort();
    _receive = receive;
    final ready = Completer<bool>();
    receive.listen((msg) {
      if (msg is SendPort) {
        _send = msg;
        msg.send({'cmd': 'init', 'paths': paths.toMap(), 'role': role});
      } else if (msg is Map && msg['cmd'] == 'ready') {
        hasTts = msg['tts'] == true;
        hasStt = msg['stt'] == true;
        alive = hasTts || hasStt;
        if (!ready.isCompleted) ready.complete(alive);
      } else if (msg is Map && msg['id'] is int) {
        _pending.remove(msg['id'])?.complete(msg);
      }
    });
    _exitPort = ReceivePort()..listen((_) => _markDead('işçi kapandı'));
    _errorPort = ReceivePort()..listen((e) => _markDead('işçi hatası: $e'));
    try {
      _isolate = await Isolate.spawn(_entry, receive.sendPort,
          debugName: 'sherpa_$role', onExit: _exitPort!.sendPort, onError: _errorPort!.sendPort);
      return await ready.future.timeout(timeout, onTimeout: () => false);
    } catch (e) {
      debugPrint('Sherpa işçisi başlatılamadı: $e');
      return false;
    }
  }

  void _markDead(String why) {
    if (!alive && _pending.isEmpty) return;
    debugPrint('Sherpa $role: $why');
    alive = false;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete({'ok': false, 'error': why});
    }
    _pending.clear();
  }

  Future<Map> _call(Map<String, Object?> message, Duration timeout) {
    if (_send == null || !alive) return Future.value({'ok': false, 'error': 'işçi çalışmıyor'});
    final id = _nextId++;
    final c = Completer<Map>();
    _pending[id] = c;
    _send!.send({...message, 'id': id});
    return c.future.timeout(timeout, onTimeout: () {
      _pending.remove(id);
      timeouts++;
      // Üst üste iki zaman aşımı: işçi takıldı say, yenisi açılsın.
      if (timeouts >= 2) alive = false;
      return {'ok': false, 'error': 'zaman aşımı'};
    }).then((r) {
      if (r['ok'] == true) timeouts = 0;
      return r;
    });
  }

  /// Metnin uzunluğuna göre makul en uzun sentez süresi.
  static Duration ttsTimeout(String text) => Duration(seconds: 15 + text.length ~/ 12);

  /// Kaydın uzunluğuna göre makul en uzun tanıma süresi.
  static Duration sttTimeout(int samples, int sampleRate) =>
      Duration(seconds: 25 + (samples / sampleRate * 4).ceil());

  Future<TtsAudio?> tts(String text, double speed) async {
    if (!hasTts || _send == null) return null;
    final r = await _call({'cmd': 'tts', 'text': text, 'speed': speed}, ttsTimeout(text));
    if (r['ok'] != true) {
      debugPrint('TTS işçi hatası: ${r['error']}');
      return null;
    }
    final data = (r['samples'] as TransferableTypedData).materialize().asFloat32List();
    return TtsAudio(data, r['sampleRate'] as int);
  }

  Future<String?> stt(Float32List samples, int sampleRate) async {
    if (!hasStt || _send == null) return null;
    final r = await _call({
      'cmd': 'stt',
      'samples': TransferableTypedData.fromList([samples]),
      'sampleRate': sampleRate,
    }, sttTimeout(samples.length, sampleRate));
    if (r['ok'] != true) {
      debugPrint('STT işçi hatası: ${r['error']}');
      return null;
    }
    return r['text'] as String;
  }

  void dispose() {
    alive = false;
    _send?.send({'cmd': 'dispose'});
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete({'ok': false, 'error': 'disposed'});
    }
    _pending.clear();
    _receive?.close();
    _exitPort?.close();
    _errorPort?.close();
    final iso = _isolate;
    Future.delayed(const Duration(milliseconds: 500), () => iso?.kill(priority: Isolate.immediate));
  }

  static void _entry(SendPort mainPort) {
    final port = ReceivePort();
    mainPort.send(port.sendPort);
    TtsEngine? tts;
    SttDecoder? rec;

    port.listen((msg) {
      if (msg is! Map) return;
      final cmd = msg['cmd'];
      if (cmd == 'init') {
        final paths = SherpaPaths.fromMap(msg['paths'] as Map);
        final role = msg['role'] as String? ?? 'both';
        try {
          sherpa.initBindings();
        } catch (_) {}
        if (paths.withTts && role != 'stt') {
          try {
            tts = paths.createTts();
          } catch (e) {
            debugPrint('Konuşma motoru açılamadı: $e');
            tts = null;
          }
        }
        if (paths.withStt && role != 'tts') {
          try {
            rec = paths.createRecognizer();
          } catch (e) {
            rec = null;
          }
        }
        mainPort.send({'cmd': 'ready', 'tts': tts != null, 'stt': rec != null});
      } else if (cmd == 'tts') {
        try {
          final audio = tts!.generate(msg['text'] as String, (msg['speed'] as num).toDouble());
          mainPort.send({
            'id': msg['id'],
            'ok': true,
            'samples': TransferableTypedData.fromList([audio.samples]),
            'sampleRate': audio.sampleRate,
          });
        } catch (e) {
          mainPort.send({'id': msg['id'], 'ok': false, 'error': '$e'});
        }
      } else if (cmd == 'stt') {
        try {
          final samples = (msg['samples'] as TransferableTypedData).materialize().asFloat32List();
          final text = rec!.recognize(samples, msg['sampleRate'] as int);
          mainPort.send({'id': msg['id'], 'ok': true, 'text': text});
        } catch (e) {
          mainPort.send({'id': msg['id'], 'ok': false, 'error': '$e'});
        }
      } else if (cmd == 'dispose') {
        tts?.free();
        rec?.free();
        port.close();
      }
    });
  }
}
