import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'package:path_provider/path_provider.dart';
import 'model_service.dart';

enum VoiceState { idle, listening, speaking }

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

  // Auto-listen: automatically start listening after TTS finishes
  bool _autoListen = true;
  bool get autoListen => _autoListen;
  set autoListen(bool value) {
    _autoListen = value;
    notifyListeners();
  }

  // Voice speed: 0.5 (slow) to 2.0 (fast), default 0.9
  double _ttsSpeed = 0.9;
  double get ttsSpeed => _ttsSpeed;
  set ttsSpeed(double value) {
    _ttsSpeed = value.clamp(0.5, 2.0);
    notifyListeners();
  }

  Function(String)? onResult;
  Function(String)? onPartialResult;

  sherpa.OfflineTts? _sherpaTts;
  sherpa.OfflineRecognizer? _sherpaRecognizer;
  final AudioPlayer _audioPlayer = AudioPlayer();
  final AudioRecorder _recorder = AudioRecorder();
  String _tempDir = '';
  Timer? _recordingTimer;
  Timer? _silenceTimer;
  Timer? _amplitudePoller;
  bool _speechDetected = false;
  DateTime? _speechStartTime; // Track when speech first detected

  // Silence detection thresholds
  static const double _speechThresholdDb = -30.0; // dB above this = speech (raised from -35)
  static const Duration _silenceTimeout = Duration(milliseconds: 1500);
  static const Duration _maxRecordDuration = Duration(seconds: 15);
  static const Duration _minSpeechDuration = Duration(milliseconds: 600); // minimum speech to process
  static const int _minRecognizedTextLength = 2; // minimum chars to accept

  Future<void> init() async {
    if (_isInitialized) return;

    final tempDir = await getTemporaryDirectory();
    _tempDir = tempDir.path;

    if (_modelService.areModelsReady) {
      await _initSherpa();
    }

    _audioPlayer.onPlayerComplete.listen((_) {
      if (_state == VoiceState.speaking) {
        _state = VoiceState.idle;
        notifyListeners();

        // Auto-listen after speaking
        if (_autoListen && _sherpaRecognizer != null) {
          Future.delayed(const Duration(milliseconds: 300), () {
            if (_state == VoiceState.idle) {
              startListening();
            }
          });
        }
      }
    });

    _isInitialized = true;
    notifyListeners();
  }

  Future<void> _initSherpa() async {
    try {
      sherpa.initBindings();
      debugPrint('sherpa_onnx bindings initialized');
    } catch (e) {
      debugPrint('sherpa_onnx bindings init (may already be done): $e');
    }

    // Init TTS
    try {
      final isRobotic = _modelService.isRoboticVoice;
      final ttsConfig = sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          vits: sherpa.OfflineTtsVitsModelConfig(
            model: _modelService.ttsModelFile,
            tokens: _modelService.ttsTokensFile,
            dataDir: _modelService.espeakDataDir,
            lengthScale: isRobotic ? 1.8 : 1.0,
          ),
          numThreads: 2,
          debug: false,
          provider: 'cpu',
        ),
        maxNumSenetences: 2,
      );

      _sherpaTts = sherpa.OfflineTts(ttsConfig);
      debugPrint('Sherpa TTS initialized successfully');
    } catch (e) {
      debugPrint('Sherpa TTS init error: $e');
      _sherpaTts = null;
    }

    // Init STT
    try {
      final sttModel = _modelService.activeSttModel;
      final sttDir = _modelService.sttModelDir;
      final sep = Platform.pathSeparator;

      final sttConfig = sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
          whisper: sherpa.OfflineWhisperModelConfig(
            encoder: '$sttDir$sep${sttModel.encoderFile}',
            decoder: '$sttDir$sep${sttModel.decoderFile}',
            language: 'tr',
            task: 'transcribe',
          ),
          tokens: '$sttDir$sep${sttModel.tokensFile}',
          numThreads: 2,
          debug: false,
          provider: 'cpu',
        ),
      );

      _sherpaRecognizer = sherpa.OfflineRecognizer(sttConfig);
      debugPrint('Sherpa STT initialized successfully');
    } catch (e) {
      debugPrint('Sherpa STT init error: $e');
      _sherpaRecognizer = null;
    }

    _useSherpa = _sherpaTts != null || _sherpaRecognizer != null;
    debugPrint('Using sherpa_onnx: $_useSherpa (TTS: ${_sherpaTts != null}, STT: ${_sherpaRecognizer != null})');
  }

  Future<void> reinitialize() async {
    _isInitialized = false;
    _useSherpa = false;
    _sherpaTts?.free();
    _sherpaTts = null;
    _sherpaRecognizer?.free();
    _sherpaRecognizer = null;
    await init();
  }

  Future<void> startListening() async {
    if (_state == VoiceState.speaking) {
      await stopSpeaking();
    }

    _state = VoiceState.listening;
    _lastRecognizedText = '';
    _speechDetected = false;
    notifyListeners();

    if (_sherpaRecognizer != null) {
      await _startSherpaListening();
    } else {
      debugPrint('STT not available - models not downloaded');
      _state = VoiceState.idle;
      notifyListeners();
    }
  }

  Future<void> _startSherpaListening() async {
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
        const RecordConfig(
          encoder: AudioEncoder.wav,
          numChannels: 1,
          sampleRate: 16000,
          bitRate: 256000,
        ),
        path: recordPath,
      );

      // Start amplitude polling for silence detection
      _speechDetected = false;
      _speechStartTime = null;
      _amplitudePoller?.cancel();
      _amplitudePoller = Timer.periodic(const Duration(milliseconds: 150), (_) async {
        try {
          final amp = await _recorder.getAmplitude();
          final db = amp.current;

          if (db > _speechThresholdDb) {
            // Speech detected
            if (!_speechDetected) {
              _speechDetected = true;
              _speechStartTime = DateTime.now();
              debugPrint('Speech detected (${db.toStringAsFixed(1)} dB)');
            }
            // Reset silence timer
            _silenceTimer?.cancel();
            _silenceTimer = null;
          } else if (_speechDetected && _silenceTimer == null) {
            // Speech was detected before, now silence - start countdown
            _silenceTimer = Timer(_silenceTimeout, () {
              debugPrint('Silence detected after speech - stopping');
              stopListening();
            });
          }
        } catch (_) {}
      });

      // Hard max recording limit
      _recordingTimer?.cancel();
      _recordingTimer = Timer(_maxRecordDuration, () {
        debugPrint('Max recording duration reached');
        stopListening();
      });
    } catch (e) {
      debugPrint('Recording start error: $e');
      _state = VoiceState.idle;
      notifyListeners();
    }
  }

  Future<void> stopListening() async {
    _recordingTimer?.cancel();
    _silenceTimer?.cancel();
    _amplitudePoller?.cancel();

    if (_sherpaRecognizer != null) {
      try {
        if (await _recorder.isRecording()) {
          final path = await _recorder.stop();
          if (path != null && path.isNotEmpty) {
            await _processRecording(path);
            return; // _processRecording handles state
          }
        }
      } catch (e) {
        debugPrint('Stop recording error: $e');
      }
    }

    if (_state != VoiceState.idle) {
      _state = VoiceState.idle;
      notifyListeners();
    }
  }

  Future<void> _processRecording(String wavPath) async {
    try {
      final file = File(wavPath);
      if (!file.existsSync()) {
        _state = VoiceState.idle;
        notifyListeners();
        return;
      }

      final bytes = await file.readAsBytes();
      final samples = _readWavSamples(bytes);
      if (samples == null || samples.isEmpty) {
        debugPrint('No audio samples from WAV');
        _state = VoiceState.idle;
        notifyListeners();
        return;
      }

      final stream = _sherpaRecognizer!.createStream();
      stream.acceptWaveform(samples: samples, sampleRate: 16000);
      _sherpaRecognizer!.decode(stream);
      final result = _sherpaRecognizer!.getResult(stream);
      stream.free();

      final text = result.text.trim();
      debugPrint('Sherpa STT result: "$text"');

      // Check minimum speech duration to filter ambient noise
      final speechDuration = _speechStartTime != null
          ? DateTime.now().difference(_speechStartTime!)
          : Duration.zero;
      final hasEnoughSpeech = _speechDetected && speechDuration >= _minSpeechDuration;

      if (text.isNotEmpty && text.length >= _minRecognizedTextLength && hasEnoughSpeech) {
        _lastRecognizedText = text;
        _state = VoiceState.idle;
        onResult?.call(text);
        notifyListeners();
      } else {
        if (text.isNotEmpty) {
          debugPrint('Filtered out short/noise STT: "$text" (speechDuration: ${speechDuration.inMilliseconds}ms, speechDetected: $_speechDetected)');
        }
        _state = VoiceState.idle;
        notifyListeners();

        // If auto-listen is on, restart listening
        if (_autoListen) {
          Future.delayed(const Duration(milliseconds: 500), () {
            if (_state == VoiceState.idle) {
              startListening();
            }
          });
        }
      }

      // Clean up temp file
      try { await file.delete(); } catch (_) {}
    } catch (e) {
      debugPrint('Process recording error: $e');
      _state = VoiceState.idle;
      notifyListeners();
    }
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

  Future<void> speak(String text) async {
    if (_state == VoiceState.listening) {
      await stopListening();
    }

    _state = VoiceState.speaking;
    notifyListeners();

    if (_sherpaTts != null) {
      await _speakWithSherpa(text);
    } else {
      debugPrint('TTS not available - models not downloaded');
      _state = VoiceState.idle;
      notifyListeners();
    }
  }

  Future<void> _speakWithSherpa(String text) async {
    try {
      debugPrint('Generating TTS for: "$text"');
      final audio = _sherpaTts!.generate(text: text, speed: _ttsSpeed);
      debugPrint('TTS generated ${audio.samples.length} samples at ${audio.sampleRate}Hz');

      if (audio.samples.isEmpty) {
        debugPrint('TTS generated empty audio');
        _state = VoiceState.idle;
        notifyListeners();
        return;
      }

      Float32List samples = audio.samples;

      // Apply robotic effect if robotic voice is selected
      if (_modelService.isRoboticVoice) {
        samples = _applyRoboticEffect(samples, audio.sampleRate);
      }

      // Write to WAV file
      final wavPath = '$_tempDir${Platform.pathSeparator}tts_output.wav';
      final wrote = sherpa.writeWave(
        filename: wavPath,
        samples: samples,
        sampleRate: audio.sampleRate,
      );
      debugPrint('WAV written: $wrote to $wavPath');

      // Play the WAV file
      await _audioPlayer.play(DeviceFileSource(wavPath));
    } catch (e, stack) {
      debugPrint('Sherpa speak error: $e\n$stack');
      _state = VoiceState.idle;
      notifyListeners();
    }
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
    try {
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint('Stop speaking error: $e');
    }
    _state = VoiceState.idle;
    notifyListeners();
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _silenceTimer?.cancel();
    _amplitudePoller?.cancel();
    _recorder.dispose();
    _audioPlayer.dispose();
    _sherpaTts?.free();
    _sherpaRecognizer?.free();
    super.dispose();
  }
}
