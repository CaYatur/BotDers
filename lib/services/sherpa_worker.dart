import 'dart:async';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// Ses modellerine giden yollar ve ayarlar. Hem ana iş parçacığında hem de arka plandaki
/// işçide aynı yapılandırma kullanılır.
class SherpaPaths {
  final bool withTts;
  final String ttsModel;
  final String ttsTokens;
  final String espeakDir;
  final double lengthScale;
  final bool withStt;
  final String sttEncoder;
  final String sttDecoder;
  final String sttTokens;

  const SherpaPaths({
    required this.withTts,
    required this.ttsModel,
    required this.ttsTokens,
    required this.espeakDir,
    required this.lengthScale,
    required this.withStt,
    required this.sttEncoder,
    required this.sttDecoder,
    required this.sttTokens,
  });

  Map<String, Object> toMap() => {
        'withTts': withTts,
        'ttsModel': ttsModel,
        'ttsTokens': ttsTokens,
        'espeakDir': espeakDir,
        'lengthScale': lengthScale,
        'withStt': withStt,
        'sttEncoder': sttEncoder,
        'sttDecoder': sttDecoder,
        'sttTokens': sttTokens,
      };

  factory SherpaPaths.fromMap(Map m) => SherpaPaths(
        withTts: m['withTts'] as bool,
        ttsModel: m['ttsModel'] as String,
        ttsTokens: m['ttsTokens'] as String,
        espeakDir: m['espeakDir'] as String,
        lengthScale: (m['lengthScale'] as num).toDouble(),
        withStt: m['withStt'] as bool,
        sttEncoder: m['sttEncoder'] as String,
        sttDecoder: m['sttDecoder'] as String,
        sttTokens: m['sttTokens'] as String,
      );

  sherpa.OfflineTts createTts() => sherpa.OfflineTts(sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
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

  sherpa.OfflineRecognizer createRecognizer() => sherpa.OfflineRecognizer(sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
          whisper: sherpa.OfflineWhisperModelConfig(
            encoder: sttEncoder,
            decoder: sttDecoder,
            language: 'tr',
            task: 'transcribe',
          ),
          tokens: sttTokens,
          numThreads: 2,
          debug: false,
          provider: 'cpu',
        ),
      ));
}

class TtsAudio {
  final Float32List samples;
  final int sampleRate;
  TtsAudio(this.samples, this.sampleRate);
}

/// Ses sentezi ve ses tanımayı ayrı bir isolate'te çalıştırır.
/// Böylece model çalışırken robot yüzü donmaz, göz kırpma ve animasyonlar akmaya devam eder.
class SherpaWorker {
  Isolate? _isolate;
  SendPort? _send;
  final _pending = <int, Completer<Map>>{};
  int _nextId = 0;
  bool hasTts = false;
  bool hasStt = false;
  ReceivePort? _receive;

  static Future<SherpaWorker?> start(SherpaPaths paths) async {
    final w = SherpaWorker();
    final ok = await w._start(paths);
    return ok ? w : null;
  }

  Future<bool> _start(SherpaPaths paths) async {
    final receive = ReceivePort();
    _receive = receive;
    final ready = Completer<bool>();
    receive.listen((msg) {
      if (msg is SendPort) {
        _send = msg;
        msg.send({'cmd': 'init', 'paths': paths.toMap()});
      } else if (msg is Map && msg['cmd'] == 'ready') {
        hasTts = msg['tts'] == true;
        hasStt = msg['stt'] == true;
        if (!ready.isCompleted) ready.complete(hasTts || hasStt);
      } else if (msg is Map && msg['id'] is int) {
        _pending.remove(msg['id'])?.complete(msg);
      }
    });
    try {
      _isolate = await Isolate.spawn(_entry, receive.sendPort, debugName: 'sherpa_worker');
      return await ready.future.timeout(const Duration(seconds: 60), onTimeout: () => false);
    } catch (e) {
      debugPrint('Sherpa işçisi başlatılamadı: $e');
      return false;
    }
  }

  Future<Map> _call(Map<String, Object?> message) {
    final id = _nextId++;
    final c = Completer<Map>();
    _pending[id] = c;
    _send!.send({...message, 'id': id});
    return c.future;
  }

  Future<TtsAudio?> tts(String text, double speed) async {
    if (!hasTts || _send == null) return null;
    final r = await _call({'cmd': 'tts', 'text': text, 'speed': speed});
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
    });
    if (r['ok'] != true) {
      debugPrint('STT işçi hatası: ${r['error']}');
      return null;
    }
    return r['text'] as String;
  }

  void dispose() {
    _send?.send({'cmd': 'dispose'});
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete({'ok': false, 'error': 'disposed'});
    }
    _pending.clear();
    _receive?.close();
    Future.delayed(const Duration(milliseconds: 500), () => _isolate?.kill(priority: Isolate.immediate));
  }

  static void _entry(SendPort mainPort) {
    final port = ReceivePort();
    mainPort.send(port.sendPort);
    sherpa.OfflineTts? tts;
    sherpa.OfflineRecognizer? rec;

    port.listen((msg) {
      if (msg is! Map) return;
      final cmd = msg['cmd'];
      if (cmd == 'init') {
        final paths = SherpaPaths.fromMap(msg['paths'] as Map);
        try {
          sherpa.initBindings();
        } catch (_) {}
        if (paths.withTts) {
          try {
            tts = paths.createTts();
          } catch (e) {
            tts = null;
          }
        }
        if (paths.withStt) {
          try {
            rec = paths.createRecognizer();
          } catch (e) {
            rec = null;
          }
        }
        mainPort.send({'cmd': 'ready', 'tts': tts != null, 'stt': rec != null});
      } else if (cmd == 'tts') {
        try {
          final audio = tts!.generate(text: msg['text'] as String, speed: (msg['speed'] as num).toDouble());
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
          final stream = rec!.createStream();
          stream.acceptWaveform(samples: samples, sampleRate: msg['sampleRate'] as int);
          rec!.decode(stream);
          final text = rec!.getResult(stream).text;
          stream.free();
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
