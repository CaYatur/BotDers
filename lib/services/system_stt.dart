import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'text_matcher.dart';

/// Ses tanıma motoru seçenekleri (cihaza özel ayar).
class SttEngines {
  /// Cihaza göre kendiliğinden seçilir.
  static const String auto = 'auto';

  /// Whisper (cihazda çalışan büyük model). Güçlü cihazlar ve bilgisayar için.
  static const String whisper = 'whisper';

  /// Android'in kendi ses tanıması (Google). Cihazı yormaz; internet gerekebilir.
  static const String system = 'system';

  /// Seda: küçük, akışlı (konuşurken yazan) Türkçe model. İnternetsiz, zayıf cihazlar için.
  static const String seda = 'seda';

  static const List<String> all = [auto, whisper, system, seda];

  static String label(String id) {
    switch (id) {
      case whisper:
        return 'Whisper (cihazda)';
      case system:
        return 'Android ses tanıma (Google)';
      case seda:
        return 'Seda (hafif, internetsiz)';
      default:
        return 'Otomatik';
    }
  }
}

/// Hangi ses tanıma motorunun kullanılacağı ve nedeni.
class SttEngineChoice {
  final String engine;
  final String reason;
  const SttEngineChoice(this.engine, this.reason);

  @override
  String toString() => '$engine ($reason)';
}

/// Ses tanıma motorunu seçer. Saf işlev: test edilebilsin diye cihaz bilgisi dışarıdan gelir.
///
/// Otomatikte: bilgisayarda ve güçlü tablette Whisper; zayıf tablette (bellek az ya da
/// Whisper hız testinde yavaş kaldı) önce Android ses tanıma, o yoksa Seda.
SttEngineChoice decideSttEngine({
  required String setting,
  required bool android,
  required bool systemAvailable,
  required int? ramMb,
  required int strongRamMb,
  required bool whisperReady,
  required bool whisperSlow,
  bool sedaSupported = true,
}) {
  SttEngineChoice light(String why) {
    if (systemAvailable) return SttEngineChoice(SttEngines.system, why);
    if (sedaSupported) {
      return SttEngineChoice(SttEngines.seda, '$why; bu cihazda Android ses tanıma hizmeti yok');
    }
    return SttEngineChoice(SttEngines.whisper, '$why ama hafif bir seçenek yok');
  }

  if (!android) {
    if (setting == SttEngines.seda && sedaSupported) {
      return const SttEngineChoice(SttEngines.seda, 'elle seçildi');
    }
    return const SttEngineChoice(SttEngines.whisper, 'bilgisayarda Whisper kullanılır');
  }
  switch (setting) {
    case SttEngines.whisper:
      if (whisperReady) return const SttEngineChoice(SttEngines.whisper, 'elle seçildi');
      return light('Whisper modeli kurulu değil');
    case SttEngines.system:
      if (systemAvailable) return const SttEngineChoice(SttEngines.system, 'elle seçildi');
      if (sedaSupported) {
        return const SttEngineChoice(SttEngines.seda, 'Android ses tanıma hizmeti bu cihazda yok');
      }
      return const SttEngineChoice(SttEngines.whisper, 'Android ses tanıma hizmeti bu cihazda yok');
    case SttEngines.seda:
      if (sedaSupported) return const SttEngineChoice(SttEngines.seda, 'elle seçildi');
      return const SttEngineChoice(SttEngines.whisper, 'Seda bu cihazda açılamıyor');
  }
  // Otomatik
  if (whisperSlow) return light('Whisper bu cihazda yavaş kaldı');
  if (ramMb == null || ramMb < strongRamMb) {
    final gb = ramMb == null ? 'bilinmiyor' : '${(ramMb / 1024).toStringAsFixed(1)} GB';
    return light('bellek $gb, Whisper bu cihazı yorar');
  }
  if (!whisperReady) return light('Whisper modeli kurulu değil');
  return const SttEngineChoice(SttEngines.whisper, 'cihaz güçlü');
}

/// Android ses tanımasının hata kodlarının Türkçe açıklaması.
String systemSttErrorText(int code) {
  switch (code) {
    case 1:
      return 'İnternet yanıt vermedi';
    case 2:
      return 'İnternet bağlantısı yok';
    case 3:
      return 'Mikrofon açılamadı';
    case 4:
      return 'Ses tanıma sunucusu hata verdi';
    case 5:
      return 'Ses tanıma hizmeti hata verdi';
    case 6:
      return 'Kimse konuşmadı';
    case 7:
      return 'Konuşma anlaşılamadı';
    case 8:
      return 'Ses tanıma meşgul';
    case 9:
      return 'Mikrofon izni yok';
    case 10:
      return 'Çok sık istek gönderildi';
    case 11:
      return 'Ses tanıma sunucusu bağlantıyı kesti';
    case 12:
      return 'Türkçe bu tanıyıcıda desteklenmiyor';
    case 13:
      return 'Türkçe dil paketi indirilmemiş';
    default:
      return 'Ses tanıma hatası ($code)';
  }
}

/// Sessizlikten ya da anlaşılamayan sesten doğan, olağan "hata"lar (sessizce yeniden dinlenir).
bool systemSttQuietError(int code) => code == 6 || code == 7;

/// İnternetle ilgili hatalar (art arda gelirse internetsiz motora geçilir).
bool systemSttNetworkError(int code) => code == 1 || code == 2 || code == 4 || code == 11;

/// Art arda gelen hatalarda yeniden dinlemeden önce beklenecek süre (ms).
/// Sessizlik hataları hemen; diğerleri giderek artan aralıklarla (tanıyıcıyı boğmamak için).
int systemSttRestartDelayMs(int code, int consecutiveErrors) {
  if (systemSttQuietError(code) && consecutiveErrors <= 3) return 150;
  if (code == 8 || code == 10) return 1200;
  final n = consecutiveErrors.clamp(1, 6);
  return const [400, 800, 1500, 3000, 6000, 10000][n - 1];
}

/// Tanıyıcının verdiği seçeneklerden birini seçer: robot adı bekleniyorsa adı geçeni,
/// sayı bekleniyorsa sayı olanı, yoksa ilkini.
String chooseSttAlternative(
  List<String> alternatives, {
  List<String>? wakeNames,
  List<String> wakeAliases = const [],
  bool wantNumber = false,
}) {
  final alts = alternatives.where((a) => a.trim().isNotEmpty).toList();
  if (alts.isEmpty) return '';
  if (alts.length == 1) return alts.first;
  if (wakeNames != null && wakeNames.isNotEmpty) {
    if (TextMatcher.findWakeWord(alts.first, wakeNames, aliases: wakeAliases) != null) return alts.first;
    for (final a in alts.skip(1)) {
      if (TextMatcher.findWakeWord(a, wakeNames, aliases: wakeAliases) != null) return a;
    }
  }
  if (wantNumber) {
    for (final a in alts) {
      if (TextMatcher.parseNumberLoose(a) != null) return a;
    }
  }
  return alts.first;
}

/// Android ses tanıma hizmetinin durumu.
class SystemSttInfo {
  final bool available;
  final bool onDevice;
  final int sdk;
  final String? service;
  const SystemSttInfo({required this.available, this.onDevice = false, this.sdk = 0, this.service});

  /// Ayarlarda gösterilecek kısa açıklama.
  String get description {
    if (!available) return 'Bu cihazda Android ses tanıma hizmeti yok';
    final who = (service ?? '').contains('google') ? 'Google' : (service ?? 'bilinmeyen hizmet');
    return onDevice ? '$who, cihaz içi tanıma var' : '$who (internet gerekebilir)';
  }
}

/// Android'in kendi ses tanımasıyla konuşan köprü (MainActivity'deki SystemStt).
class SystemStt {
  static const _method = MethodChannel('botders/system_stt');
  static const _events = EventChannel('botders/system_stt/events');

  static bool get supported => !kIsWeb && Platform.isAndroid;

  StreamSubscription? _sub;
  void Function(Map<String, dynamic> event)? onEvent;

  void listen() {
    _sub ??= _events.receiveBroadcastStream().listen((e) {
      if (e is Map) onEvent?.call(Map<String, dynamic>.from(e));
    }, onError: (e) => debugPrint('Android ses tanıma olayı: $e'));
  }

  Future<SystemSttInfo> info() async {
    if (!supported) return const SystemSttInfo(available: false);
    try {
      final m = await _method.invokeMapMethod<String, dynamic>('info');
      return SystemSttInfo(
        available: m?['available'] == true,
        onDevice: m?['onDevice'] == true,
        sdk: (m?['sdk'] as num?)?.toInt() ?? 0,
        service: m?['service'] as String?,
      );
    } catch (e) {
      debugPrint('Android ses tanıma bilgisi alınamadı: $e');
      return const SystemSttInfo(available: false);
    }
  }

  Future<bool> start({
    String lang = 'tr-TR',
    bool preferOffline = false,
    bool onDevice = true,
    bool muteBeep = true,
    int silenceMs = 0,
  }) async {
    try {
      return await _method.invokeMethod<bool>('start', {
            'lang': lang,
            'preferOffline': preferOffline,
            'onDevice': onDevice,
            'muteBeep': muteBeep,
            'silenceMs': silenceMs,
          }) ==
          true;
    } catch (e) {
      debugPrint('Android ses tanıma başlatılamadı: $e');
      return false;
    }
  }

  Future<void> stop() => _call('stop');
  Future<void> cancel() => _call('cancel');
  Future<void> unmute() => _call('unmute');

  Future<void> _call(String m) async {
    try {
      await _method.invokeMethod(m);
    } catch (e) {
      debugPrint('Android ses tanıma $m: $e');
    }
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}
