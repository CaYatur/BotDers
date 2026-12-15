import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// Konuşma bölümünün kayıttaki yeri (örnek sayısı olarak).
class SpeechSpan {
  final int start;
  final int length;
  const SpeechSpan(this.start, this.length);
  int get end => start + length;
  @override
  String toString() => 'SpeechSpan($start, $length)';
}

/// Silero VAD'ı (konuşma algılayıcı) ayrı bir isolate'te çalıştırır.
///
/// Mikrofon sesi küçük parçalar hâlinde [feed] ile gönderilir; işçi her parçadan sonra
/// "şu an konuşma var mı" bilgisini ve biten konuşma bölümlerinin yerini döndürür.
/// Gürültü (sınıf uğultusu, sandalye sesi) konuşma sayılmaz; böylece robot konuşmanın
/// bittiğini gürültüde de anlar ve ses tanımaya yalnızca konuşulan kısım gider.
class VadWorker {
  Isolate? _isolate;
  SendPort? _send;
  ReceivePort? _receive;
  final _pending = <int, Completer<Map>>{};
  int _nextId = 0;
  bool alive = false;

  /// Her parça işlendikten sonra çağrılır: konuşma var mı, yeni biten bölümler.
  void Function(bool speaking, List<SpeechSpan> spans)? onUpdate;

  static Future<VadWorker?> start(String modelPath) async {
    final w = VadWorker();
    if (!await w._start(modelPath)) {
      w.dispose();
      return null;
    }
    return w;
  }

  Future<bool> _start(String modelPath) async {
    final receive = ReceivePort();
    _receive = receive;
    final ready = Completer<bool>();
    receive.listen((msg) {
      if (msg is SendPort) {
        _send = msg;
        msg.send({'cmd': 'init', 'model': modelPath});
      } else if (msg is Map && msg['cmd'] == 'ready') {
        alive = msg['ok'] == true;
        if (!alive) debugPrint('Konuşma algılayıcı açılamadı: ${msg['error']}');
        if (!ready.isCompleted) ready.complete(alive);
      } else if (msg is Map && msg['cmd'] == 'update') {
        onUpdate?.call(msg['speaking'] == true, decodeSpans(msg['spans']));
      } else if (msg is Map && msg['id'] is int) {
        _pending.remove(msg['id'])?.complete(msg);
      }
    });
    try {
      _isolate = await Isolate.spawn(_entry, receive.sendPort, debugName: 'vad');
      return await ready.future.timeout(const Duration(seconds: 20), onTimeout: () => false);
    } catch (e) {
      debugPrint('Konuşma algılayıcı başlatılamadı: $e');
      return false;
    }
  }

  /// Yeni bir dinlemeye başlar: konum sayacı sıfırlanır.
  void begin() => _send?.send({'cmd': 'begin'});

  /// Mikrofon sesinden bir parça (16 kHz, -1..1).
  void feed(Float32List samples) {
    if (_send == null || !alive || samples.isEmpty) return;
    _send!.send({'cmd': 'feed', 'samples': TransferableTypedData.fromList([samples])});
  }

  /// Dinleme bitti: kalan konuşma bölümlerini döndürür.
  Future<List<SpeechSpan>> finish() async {
    if (_send == null || !alive) return const [];
    final id = _nextId++;
    final c = Completer<Map>();
    _pending[id] = c;
    _send!.send({'cmd': 'finish', 'id': id});
    final r = await c.future.timeout(const Duration(seconds: 3), onTimeout: () {
      _pending.remove(id);
      return const {};
    });
    return decodeSpans(r['spans']);
  }

  void dispose() {
    alive = false;
    _send?.send({'cmd': 'dispose'});
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete(const {});
    }
    _pending.clear();
    _receive?.close();
    final iso = _isolate;
    Future.delayed(const Duration(milliseconds: 300), () => iso?.kill(priority: Isolate.immediate));
  }

  static List<SpeechSpan> decodeSpans(Object? raw) {
    if (raw is! List) return const [];
    final out = <SpeechSpan>[];
    for (var i = 0; i + 1 < raw.length; i += 2) {
      out.add(SpeechSpan(raw[i] as int, raw[i + 1] as int));
    }
    return out;
  }

  /// Silero ayarları: kısa duraksamalar bölümü bölmez, çok kısa sesler konuşma sayılmaz.
  static sherpa.VadModelConfig config(String model) => sherpa.VadModelConfig(
        sileroVad: sherpa.SileroVadModelConfig(
          model: model,
          threshold: 0.5,
          minSilenceDuration: 0.3,
          minSpeechDuration: 0.2,
          windowSize: 512,
          maxSpeechDuration: 30,
        ),
        sampleRate: 16000,
        numThreads: 1,
        debug: false,
      );

  static void _entry(SendPort mainPort) {
    final port = ReceivePort();
    mainPort.send(port.sendPort);
    sherpa.VoiceActivityDetector? vad;
    String model = '';

    List<int> drain() {
      final spans = <int>[];
      while (vad != null && !vad!.isEmpty()) {
        final seg = vad!.front();
        spans
          ..add(seg.start)
          ..add(seg.samples.length);
        vad!.pop();
      }
      return spans;
    }

    void open() {
      vad?.free();
      vad = sherpa.VoiceActivityDetector(config: config(model), bufferSizeInSeconds: 60);
    }

    port.listen((msg) {
      if (msg is! Map) return;
      switch (msg['cmd']) {
        case 'init':
          model = msg['model'] as String;
          try {
            try {
              sherpa.initBindings();
            } catch (_) {}
            open();
            mainPort.send({'cmd': 'ready', 'ok': true});
          } catch (e) {
            mainPort.send({'cmd': 'ready', 'ok': false, 'error': '$e'});
          }
          break;
        case 'begin':
          // Her dinleme yeni bir algılayıcıyla başlar; bölümlerin yeri kaydın başından sayılır.
          try {
            open();
          } catch (e) {
            debugPrint('VAD: $e');
          }
          break;
        case 'feed':
          final v = vad;
          if (v == null) break;
          final samples = (msg['samples'] as TransferableTypedData).materialize().asFloat32List();
          v.acceptWaveform(samples);
          mainPort.send({'cmd': 'update', 'speaking': v.isDetected(), 'spans': drain()});
          break;
        case 'finish':
          vad?.flush();
          mainPort.send({'id': msg['id'], 'spans': drain()});
          break;
        case 'dispose':
          vad?.free();
          vad = null;
          port.close();
          break;
      }
    });
  }
}

/// Konuşma bölümlerini kayıttan kesip tek bir sese dizer.
///
/// Her bölümün önüne ve arkasına biraz pay bırakılır (ilk ve son heceler kırpılmasın),
/// birbirine yakın bölümler birleştirilir, aralara kısa bir sessizlik konur. Böylece
/// Whisper'a uzun gürültü değil, yalnızca konuşulan kısım gider.
class SpeechAssembler {
  static const int sampleRate = 16000;
  static const double leadPadSec = 0.25;
  static const double tailPadSec = 0.30;
  static const double gapSec = 0.20;

  /// [audio]: kaydın tamamı (ya da sonu); [offset]: audio[0]'ın kayıttaki yeri.
  static Float32List assemble(Float32List audio, int offset, List<SpeechSpan> spans) {
    if (spans.isEmpty || audio.isEmpty) return Float32List(0);
    final lead = (leadPadSec * sampleRate).round();
    final tail = (tailPadSec * sampleRate).round();
    final sorted = [...spans]..sort((a, b) => a.start.compareTo(b.start));
    // Pay eklenmiş aralıklar, kayıt sınırları içinde; çakışanlar birleşir.
    final ranges = <List<int>>[];
    for (final s in sorted) {
      var a = math.max(offset, s.start - lead);
      var b = math.min(offset + audio.length, s.end + tail);
      if (b <= a) continue;
      if (ranges.isNotEmpty && a <= ranges.last[1]) {
        ranges.last[1] = math.max(ranges.last[1], b);
      } else {
        ranges.add([a, b]);
      }
    }
    if (ranges.isEmpty) return Float32List(0);
    final gap = (gapSec * sampleRate).round();
    var total = 0;
    for (final r in ranges) {
      total += r[1] - r[0];
    }
    total += gap * (ranges.length - 1);
    final out = Float32List(total);
    var pos = 0;
    for (var i = 0; i < ranges.length; i++) {
      final r = ranges[i];
      out.setRange(pos, pos + r[1] - r[0], audio, r[0] - offset);
      pos += r[1] - r[0];
      if (i < ranges.length - 1) pos += gap;
    }
    return out;
  }

  /// Bölümlerdeki toplam konuşma süresi (ms).
  static int voicedMs(List<SpeechSpan> spans) {
    var n = 0;
    for (final s in spans) {
      n += s.length;
    }
    return n * 1000 ~/ sampleRate;
  }
}
