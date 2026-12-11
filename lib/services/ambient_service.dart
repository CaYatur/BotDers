import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/face_config.dart';
import 'music_service.dart';
import 'profile_service.dart';
import 'robot_state.dart';
import 'stats_service.dart';
import 'voice_service.dart';

/// Robotun "ortamla" ilgili küçük işleri: gürültü uyarısı ve boşta mimikler.
class AmbientService extends ChangeNotifier {
  final ProfileService _profiles;
  final RobotState _robot;
  final VoiceService _voice;
  final MusicService _music;
  StatsService? stats;

  /// Uyarı cümlesini sohbet servisi üzerinden söyletmek için.
  Future<void> Function(String text, Emotion emotion)? speakHook;

  AmbientService(this._profiles, this._robot, this._voice, this._music);

  Timer? _timer;
  final _rng = Random();

  // Gürültü
  final List<bool> _loud = [];
  DateTime _lastWarning = DateTime.fromMillisecondsSinceEpoch(0);
  double noiseLevel = 0; // 0..1 (ekrandaki gösterge için)
  bool get measuring => DateTime.now().difference(_voice.lastDbAt).inMilliseconds < 1500;

  // Mimikler
  DateTime _nextExpression = DateTime.now().add(const Duration(seconds: 20));

  static const _expressions = [Emotion.wink, Emotion.happy, Emotion.thinking, Emotion.surprised, Emotion.love, Emotion.confused];

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  bool get _busy =>
      _voice.state == VoiceState.speaking ||
      _voice.state == VoiceState.thinking ||
      _robot.announcing ||
      _music.isActive ||
      _robot.isSleeping;

  void _tick() {
    final p = _profiles.profile;
    final now = DateTime.now();

    // ---- Gürültü ----
    if (p.feature('noiseWarning') && measuring && _voice.state == VoiceState.listening) {
      final cfg = p.noise;
      final db = _voice.lastDb;
      final level = ((db + 50) / 50).clamp(0.0, 1.0);
      if ((level - noiseLevel).abs() > 0.02) {
        noiseLevel = level;
        notifyListeners();
      }
      _loud.add(db > cfg.thresholdDb);
      while (_loud.length > cfg.seconds) {
        _loud.removeAt(0);
      }
      final loudCount = _loud.where((x) => x).length;
      if (_loud.length >= cfg.seconds &&
          loudCount >= (cfg.seconds * 0.8).ceil() &&
          now.difference(_lastWarning).inSeconds >= cfg.cooldownSeconds &&
          !_busy &&
          cfg.phrases.isNotEmpty) {
        _lastWarning = now;
        _loud.clear();
        stats?.event('noise');
        final text = _profiles.pick(cfg.phrases);
        if (speakHook != null) {
          speakHook!(text, Emotion.surprised);
        } else {
          _voice.speak(_profiles.fill(text));
        }
      }
    } else {
      if (_loud.isNotEmpty) _loud.clear();
      if (noiseLevel != 0) {
        noiseLevel = 0;
        notifyListeners();
      }
    }

    // ---- Boşta mimikler ----
    if (p.feature('idleExpressions') && !_busy && _robot.gameBadge.isEmpty) {
      final quietFor = now.difference(_robot.lastInteraction);
      if (now.isAfter(_nextExpression) && quietFor.inSeconds > 8 && _robot.transientEmotion == Emotion.neutral) {
        final e = _expressions[_rng.nextInt(_expressions.length)];
        _robot.setEmotion(e, hold: Duration(milliseconds: 1200 + _rng.nextInt(1200)));
        _scheduleNext(p.interaction.idleExpressionSeconds);
      }
    }
  }

  void _scheduleNext(int base) {
    final jitter = 0.6 + _rng.nextDouble() * 0.8;
    _nextExpression = DateTime.now().add(Duration(milliseconds: (base * 1000 * jitter).round()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
