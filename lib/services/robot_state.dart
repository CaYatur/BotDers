import 'dart:async';

import 'package:flutter/foundation.dart';
import '../models/face_config.dart';

/// Robotun anlık durumu: duygu, uyku, konuşma oturumu.
class RobotState extends ChangeNotifier {
  Emotion _emotion = Emotion.neutral;
  DateTime _emotionUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// Geçici duygu (cevapla birlikte gelir). Süresi dolunca normale döner.
  Emotion get transientEmotion =>
      DateTime.now().isBefore(_emotionUntil) ? _emotion : Emotion.neutral;

  void setEmotion(Emotion e, {Duration hold = const Duration(seconds: 6)}) {
    _emotion = e;
    _emotionUntil = DateTime.now().add(hold);
    notifyListeners();
  }

  // ---------- Uyku ----------
  bool _manualSleep = false;
  bool _scheduledSleep = false;
  DateTime _wakeOverrideUntil = DateTime.fromMillisecondsSinceEpoch(0);

  bool get manualSleep => _manualSleep;
  bool get scheduledSleep => _scheduledSleep && DateTime.now().isAfter(_wakeOverrideUntil);
  bool get isSleeping => _manualSleep || scheduledSleep;

  set manualSleep(bool v) {
    if (_manualSleep == v) return;
    _manualSleep = v;
    notifyListeners();
  }

  set scheduledSleep(bool v) {
    if (_scheduledSleep == v) return;
    _scheduledSleep = v;
    notifyListeners();
  }

  /// Mesai dışında dokunulunca bir süreliğine uyandırır.
  void wakeFor(Duration d) {
    _manualSleep = false;
    _wakeOverrideUntil = DateTime.now().add(d);
    notifyListeners();
  }

  void wakeUp() {
    _manualSleep = false;
    if (_scheduledSleep) _wakeOverrideUntil = DateTime.now().add(const Duration(minutes: 10));
    notifyListeners();
  }

  // ---------- Konuşma oturumu (isimle uyandırma için) ----------
  DateTime _sessionUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime lastInteraction = DateTime.now();

  bool get inSession => DateTime.now().isBefore(_sessionUntil);

  void openSession(int seconds) {
    final wasIn = inSession;
    _sessionUntil = DateTime.now().add(Duration(seconds: seconds));
    _sessionEndTimer?.cancel();
    // Oturum bitince ekrandaki "Dinliyorum / Adımı söyle" göstergesi güncellensin.
    _sessionEndTimer = Timer(Duration(seconds: seconds, milliseconds: 50), notifyListeners);
    if (!wasIn) notifyListeners();
  }

  Timer? _sessionEndTimer;

  // ---------- Ekranda kısa ipucu (ör. "Benimle konuşmak için önce adımı söyle") ----------
  String _hint = '';
  String get hint => _hint;
  Timer? _hintTimer;
  void showHint(String text, {Duration duration = const Duration(seconds: 6)}) {
    _hint = text;
    _hintTimer?.cancel();
    _hintTimer = Timer(duration, () {
      _hint = '';
      notifyListeners();
    });
    notifyListeners();
  }

  void clearHint() {
    if (_hint.isEmpty) return;
    _hintTimer?.cancel();
    _hint = '';
    notifyListeners();
  }

  void markInteraction() {
    lastInteraction = DateTime.now();
  }

  // ---------- Meşguliyet (duyuru yapılıyor) ----------
  bool _announcing = false;
  bool get announcing => _announcing;
  set announcing(bool v) {
    _announcing = v;
    notifyListeners();
  }

  /// Yüze göstermek için kısa bir durum yazısı (ör. "Uzaktan yönetim bağlı").
  String _banner = '';
  String get banner => _banner;
  void showBanner(String text) {
    _banner = text;
    notifyListeners();
  }

  // ---------- Sayaç (etkinlik zamanlayıcısı) ----------
  DateTime? _timerEnd;
  int _timerTotalSeconds = 0;
  DateTime? get timerEnd => _timerEnd;
  int get timerTotalSeconds => _timerTotalSeconds;
  bool get timerActive => _timerEnd != null;

  /// Kalan süre; sayaç yoksa null.
  Duration? get timerRemaining {
    if (_timerEnd == null) return null;
    final r = _timerEnd!.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  void startTimer(Duration d) {
    _timerEnd = DateTime.now().add(d);
    _timerTotalSeconds = d.inSeconds;
    notifyListeners();
  }

  void cancelTimer() {
    if (_timerEnd == null) return;
    _timerEnd = null;
    notifyListeners();
  }

  // ---------- Oyun skoru (ekranda göstermek için) ----------
  String _gameBadge = '';
  String get gameBadge => _gameBadge;
  set gameBadge(String v) {
    if (_gameBadge == v) return;
    _gameBadge = v;
    notifyListeners();
  }
}
