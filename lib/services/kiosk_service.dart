import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/bot_profile.dart';

/// Tablet/kiosk ayarlarını uygular: ekran yönü, tam ekran, ekranı açık tutma,
/// uygulamaya sabitleme ve ana ekran uygulaması olma (yalnız Android).
class KioskService extends ChangeNotifier {
  static const _channel = MethodChannel('botders/kiosk');

  bool get isAndroid => !kIsWeb && Platform.isAndroid;

  bool _locked = false;
  bool get locked => _locked;

  Future<void> apply(KioskSettings k) async {
    switch (k.orientation) {
      case 'landscape':
        await SystemChrome.setPreferredOrientations(
            [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
        break;
      case 'portrait':
        await SystemChrome.setPreferredOrientations(
            [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
        break;
      default:
        await SystemChrome.setPreferredOrientations([]);
    }
    if (k.immersive) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    await _call('keepScreenOn', {'on': k.keepScreenOn});
  }

  /// Uygulamaya sabitle: geri/ana ekran tuşları uygulamadan çıkaramaz.
  /// Cihaz yönetici (device owner) değilse Android bir onay penceresi gösterir.
  Future<bool> lockToApp() async {
    final ok = await _call('startLockTask') == true;
    if (ok) {
      _locked = true;
      notifyListeners();
    }
    return ok;
  }

  Future<bool> unlock() async {
    final ok = await _call('stopLockTask') == true;
    _locked = false;
    notifyListeners();
    return ok;
  }

  /// Uykuda ekranı karart (0..1), uyanınca sistem parlaklığına dön (-1).
  Future<void> setBrightness(double value) => _call('setBrightness', {'value': value});

  Future<bool> setLauncher(bool on) async => await _call('setLauncher', {'on': on}) == true;
  Future<bool> isLauncher() async => await _call('isLauncher') == true;

  Future<dynamic> _call(String method, [Map<String, dynamic>? args]) async {
    if (!isAndroid) return null;
    try {
      return await _channel.invokeMethod(method, args);
    } catch (e) {
      debugPrint('Kiosk $method hata: $e');
      return null;
    }
  }
}
