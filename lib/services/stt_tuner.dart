import 'dart:async';
import 'package:flutter/foundation.dart';

import 'model_service.dart';
import 'storage_service.dart';
import 'system_stt.dart';
import 'voice_service.dart';

/// Ses tanıma modelini tabletin gücüne göre seçer.
///
/// Bir model bu cihazda ilk kez açıldığında kısa bir hız testi yapılır. Test, ayarlardaki
/// sınırdan uzun sürerse bir alt modele geçilir (Turbo → Small → Base); alt model inmemişse
/// arka planda indirilir. Her model ve çekirdek sayısı için test bir kez yapılır; böylece
/// yöneticinin elle seçtiği model sonradan değiştirilmez.
class SttTuner extends ChangeNotifier {
  final StorageService storage;
  final ModelService models;
  final VoiceService voice;

  SttTuner(this.storage, this.models, this.voice);

  bool _running = false;
  bool get running => _running;

  /// Son durum açıklaması (ayarlarda gösterilir).
  String status = '';

  /// Son test sonucu.
  SttBenchmark? last;

  /// Daha hafif model sırası.
  static const List<String> ladder = ['whisper-turbo', 'whisper-small', 'whisper-base'];

  /// [current] yavaşsa geçilecek bir alt model (yoksa null).
  static String? lighterThan(String current) {
    final i = ladder.indexOf(current);
    if (i < 0 || i + 1 >= ladder.length) return null;
    return ladder[i + 1];
  }

  /// Test süresi sınırı aşıyor mu?
  static bool isSlow(int ms, int limitMs) => ms > limitMs;

  static String benchKey(String modelId, int threads) => '$modelId@$threads';

  String get _activeKey => benchKey(models.activeSttId, VoiceService.sttThreadCount());

  /// Etkin modelin bu cihazdaki kayıtlı test süresi (yoksa null).
  int? get activeBenchMs => storage.sttBenchMs(_activeKey);

  /// Açılıştan biraz sonra çağrılır: etkin model bu cihazda hiç denenmediyse dener.
  Future<void> maybeAutoTune() async {
    if (!storage.sttAutoPick || _running || !voice.canListen) return;
    // Hız testi yalnızca Whisper için (Android tanıması ve Seda zaten hafif).
    if (voice.activeEngine != SttEngines.whisper) return;
    if (storage.sttBenchMs(_activeKey) != null) return;
    await runTest(autoSwitch: true);
  }

  /// Hız testini çalıştırır. [autoSwitch] açıksa yavaş modelden bir alt modele geçer.
  Future<SttBenchmark?> runTest({bool autoSwitch = false, int depth = 0}) async {
    if (_running) return null;
    _running = true;
    status = 'Hız testi yapılıyor…';
    notifyListeners();
    SttBenchmark? r;
    try {
      // Robot konuşuyor ya da bir cümleyi çeviriyorsa bitmesini bekle (en fazla 30 sn).
      for (var i = 0; i < 60 && voice.state == VoiceState.thinking; i++) {
        await Future.delayed(const Duration(milliseconds: 500));
      }
      r = await voice.benchmarkStt();
      if (r == null) {
        status = 'Hız testi yapılamadı (ses tanıma hazır değil).';
        return null;
      }
      last = r;
      await storage.setSttBenchMs(benchKey(r.modelId, r.threads), r.ms);
      final limit = storage.sttSlowLimitMs;
      final name = models.activeSttModel.name;
      final secs = (r.ms / 1000).toStringAsFixed(1);
      status = '$name bu cihazda $secs sn sürdü (${r.threads} çekirdek).';
      debugPrint('STT hız testi: ${r.modelId} ${r.ms} ms, "${r.heard}"');
      if (!autoSwitch || !isSlow(r.ms, limit)) return r;
      // Otomatik motor seçiminde ve hafif bir seçenek varken (Android tanıması ya da Seda)
      // Whisper'ı küçültmek yerine hafif motora geç: zayıf cihazda Whisper'ın her boyu ağır.
      if (storage.sttEngine == SttEngines.auto && voice.hasLightEngine) {
        await storage.setSttWhisperSlow(true);
        voice.whisperSlow = true;
        await voice.reinitialize();
        status = '$name bu cihazda yavaş ($secs sn); ${SttEngines.label(voice.activeEngine)} kullanılıyor.';
        notifyListeners();
        return r;
      }
      final next = lighterThan(r.modelId);
      if (next == null) {
        status += ' Daha hafif model yok.';
        return r;
      }
      final option = ModelService.availableSttModels.firstWhere((m) => m.id == next);
      if (!models.isSttModelDownloaded(option)) {
        status = '$name bu cihazda yavaş ($secs sn). ${option.name} indiriliyor…';
        notifyListeners();
        final ok = await models.downloadSttModelOption(option);
        if (!ok || !models.isSttModelDownloaded(option)) {
          status = '$name bu cihazda yavaş ($secs sn) ama ${option.name} indirilemedi; $name ile devam ediliyor.';
          return r;
        }
      }
      models.setActiveStt(next);
      status = '$name bu cihazda yavaş ($secs sn), ${option.name} modeline geçildi.';
      notifyListeners();
      await voice.reinitialize();
    } catch (e) {
      status = 'Hız testi hatası: $e';
      return r;
    } finally {
      _running = false;
      notifyListeners();
    }
    // Yeni model de bu cihazda denensin (yavaşsa bir alt modele daha geçilir).
    if (depth < 2 && storage.sttBenchMs(_activeKey) == null) {
      final prev = status;
      final r2 = await runTest(autoSwitch: true, depth: depth + 1);
      if (r2 != null) status = '$prev ${status}';
      notifyListeners();
      return r2;
    }
    return r;
  }
}
