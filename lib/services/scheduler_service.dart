import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/bot_profile.dart';
import '../models/face_config.dart';
import 'music_service.dart';
import 'profile_service.dart';
import 'robot_state.dart';
import 'voice_service.dart';

/// Zamanlı işler: duyurular, zamanlı şarkılar, mesai dışı uyku ve boşta kendiliğinden konuşma.
class SchedulerService extends ChangeNotifier {
  final ProfileService _profile;
  final VoiceService _voice;
  final MusicService _music;
  final RobotState _robot;

  SchedulerService(this._profile, this._voice, this._music, this._robot);

  Timer? _timer;
  final Map<String, String> _firedOn = {}; // duyuru id -> "yyyy-mm-dd HH:mm"
  DateTime _lastIdleChatter = DateTime.now();
  final List<Announcement> _queue = [];
  bool _running = false;
  bool _wasSleeping = false;

  /// Uyandırılınca veya duyuru bitince çağrılır (ör. sohbet servisinin selamı).
  VoidCallback? onWake;

  /// Boşta konuşma cümlesini sohbet servisi üzerinden söyletmek için.
  Future<void> Function(String text, Emotion emotion)? speakHook;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
    _tick();
  }

  bool isWorkingTime(DateTime now) {
    final k = _profile.profile.kiosk;
    if (!k.workDays.contains(now.weekday)) return false;
    final start = Announcement(time: k.workStart).minuteOfDay;
    final end = Announcement(time: k.workEnd).minuteOfDay;
    final m = now.hour * 60 + now.minute;
    if (start <= end) return m >= start && m < end;
    return m >= start || m < end; // gece yarısını geçen aralık
  }

  void _tick() {
    final now = DateTime.now();
    final p = _profile.profile;

    // Mesai dışı uyku
    _robot.scheduledSleep = p.feature('sleepSchedule') && !isWorkingTime(now);
    final sleeping = _robot.isSleeping;
    if (sleeping != _wasSleeping) {
      _wasSleeping = sleeping;
      if (sleeping) {
        _voice.suspendListening();
        if (_voice.state == VoiceState.speaking) _voice.stopSpeaking();
        _music.stop();
      } else {
        _voice.resumeListening();
        onWake?.call();
      }
    }

    // Duyurular
    if (p.feature('announcements') && !_robot.scheduledSleep) {
      final minute = now.hour * 60 + now.minute;
      for (final a in p.announcements) {
        if (!a.enabled || !a.days.contains(now.weekday)) continue;
        if (a.type != 'speak' && !p.feature('music')) {
          if (a.type == 'music') continue;
        }
        final m = a.minuteOfDay;
        // Tam dakikasında veya en geç 1 dakika gecikmeyle (meşgulken kaçmasın)
        if (minute == m || minute == m + 1) {
          final fireKey = '${now.year}-${now.month}-${now.day} ${a.time}';
          if (_firedOn[a.id] == fireKey) continue;
          _firedOn[a.id] = fireKey;
          _queue.add(a);
        }
      }
      if (_queue.isNotEmpty) _runQueue();
    }

    // Boşta kendiliğinden konuşma
    if (p.feature('idleChatter') && !sleeping && !_running && !_music.isActive) {
      final interval = Duration(minutes: p.conversation.idleIntervalMin);
      final idleFor = now.difference(_robot.lastInteraction);
      final sinceChatter = now.difference(_lastIdleChatter);
      final voiceFree = _voice.state == VoiceState.idle || _voice.state == VoiceState.listening;
      if (idleFor > interval && sinceChatter > interval && voiceFree && p.conversation.idlePhrases.isNotEmpty) {
        _lastIdleChatter = now;
        final text = _profile.fill(_profile.pick(p.conversation.idlePhrases));
        if (speakHook != null) {
          speakHook!(text, Emotion.happy);
        } else {
          _voice.speak(text);
        }
      }
    }
  }

  Future<void> _runQueue() async {
    if (_running) return;
    _running = true;
    try {
      while (_queue.isNotEmpty) {
        await fire(_queue.removeAt(0));
      }
    } finally {
      _running = false;
    }
  }

  /// Duyuruyu hemen yapar (yönetim panelindeki "Şimdi dene" de bunu kullanır).
  Future<void> fire(Announcement a) async {
    final p = _profile.profile;
    _robot.manualSleep = false;
    _robot.announcing = true;
    _robot.markInteraction();
    final musicWasPlaying = _music.isPlaying;
    if (musicWasPlaying) await _music.pauseForAnnouncement();
    _voice.suspendListening();
    try {
      if (a.type == 'speak' || a.type == 'both') {
        final text = _profile.fill(a.text);
        for (var i = 0; i < a.repeat; i++) {
          _robot.setEmotion(Emotion.happy, hold: const Duration(seconds: 20));
          speakingText = text;
          notifyListeners();
          await _voice.speak(text);
          if (i < a.repeat - 1 && a.gapSeconds > 0) {
            await Future.delayed(Duration(seconds: a.gapSeconds));
          }
        }
      }
      if ((a.type == 'music' || a.type == 'both') && p.feature('music')) {
        final song = p.songById(a.songId) ?? _music.defaultSong();
        if (song != null) {
          if (musicWasPlaying) await _music.stop();
          _voice.resumeListening(); // müzik kendi susturmasını yapar
          await _music.play(song);
          return;
        }
      }
    } catch (e) {
      debugPrint('Duyuru hatası: $e');
    } finally {
      speakingText = '';
      _robot.announcing = false;
      notifyListeners();
    }
    _voice.resumeListening();
    if (musicWasPlaying) await _music.resumeAfterAnnouncement();
  }

  /// Duyuru sırasında altyazıda gösterilecek metin.
  String speakingText = '';

  /// Bugünkü sıradaki duyuru (yönetim ekranında göstermek için).
  Announcement? nextAnnouncement() {
    final now = DateTime.now();
    final minute = now.hour * 60 + now.minute;
    Announcement? best;
    for (final a in _profile.profile.announcements) {
      if (!a.enabled || !a.days.contains(now.weekday)) continue;
      if (a.minuteOfDay > minute && (best == null || a.minuteOfDay < best.minuteOfDay)) best = a;
    }
    return best;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
