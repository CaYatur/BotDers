import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '../models/bot_profile.dart';
import 'profile_service.dart';
import 'voice_service.dart';

/// Şarkı çalar. Çalarken mikrofonu kapatır ki robot kendi şarkısını "duymasın".
class MusicService extends ChangeNotifier {
  final ProfileService _profile;
  final VoiceService _voice;
  final AudioPlayer _player = AudioPlayer();

  MusicService(this._profile, this._voice) {
    _player.onPlayerComplete.listen((_) => _onEnded());
  }

  Song? _current;
  Song? get current => _current;
  bool _playing = false;
  bool _paused = false;
  bool get isPlaying => _playing && !_paused;
  bool get isActive => _playing;
  Completer<void>? _done;

  /// Şarkıyı çalar. Dönen Future şarkı bitince (veya durdurulunca) tamamlanır.
  Future<bool> play(Song song) async {
    final path = _profile.songPath(song);
    if (path == null) return false;
    if (_playing) await stop();
    if (_voice.state == VoiceState.speaking) await _voice.stopSpeaking();
    _voice.suspendListening();
    _current = song;
    _playing = true;
    _paused = false;
    _done = Completer<void>();
    notifyListeners();
    try {
      await _player.setVolume(_profile.profile.conversation.musicVolume);
      await _player.play(DeviceFileSource(path));
      return true;
    } catch (e) {
      debugPrint('Müzik çalma hatası: $e');
      _onEnded();
      return false;
    }
  }

  /// Şarkı bitene kadar bekler.
  Future<void> waitUntilDone() => _done?.future ?? Future.value();

  Song? defaultSong() {
    for (final s in _profile.profile.songs) {
      if (_profile.songAvailable(s)) return s;
    }
    return null;
  }

  /// Bir cümle hangi şarkıyı istiyor? Anahtar kelimesi geçen şarkıyı, yoksa ilk şarkıyı verir.
  Song? songForRequest(String normalizedInput) {
    for (final s in _profile.profile.songs) {
      for (final k in s.keywords) {
        if (k.trim().isNotEmpty && normalizedInput.contains(k.trim().toLowerCase())) return s;
      }
    }
    return defaultSong();
  }

  /// Duyuru için geçici olarak durdurur.
  Future<void> pauseForAnnouncement() async {
    if (!isPlaying) return;
    _paused = true;
    await _player.pause();
    notifyListeners();
  }

  Future<void> resumeAfterAnnouncement() async {
    if (!_playing || !_paused) return;
    _paused = false;
    await _player.resume();
    notifyListeners();
  }

  Future<void> stop() async {
    if (!_playing) return;
    try {
      await _player.stop();
    } catch (_) {}
    _onEnded();
  }

  void _onEnded() {
    if (!_playing) return;
    _playing = false;
    _paused = false;
    _current = null;
    _voice.resumeListening();
    final d = _done;
    _done = null;
    if (d != null && !d.isCompleted) d.complete();
    notifyListeners();
  }

  void applyVolume() {
    _player.setVolume(_profile.profile.conversation.musicVolume);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }
}
