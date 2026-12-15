import 'package:bot_ders/services/model_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pref = ['whisper-small', 'whisper-base', 'whisper-tiny'];

  test('hiç model yokken önerilen model seçilir (kurulumda indirilecek)', () {
    expect(
        ModelService.pickUsableId(
            current: 'whisper-small', recommended: 'whisper-small', preference: pref, isDownloaded: (_) => false),
        'whisper-small');
  });

  test('seçili model indirilmişse değişmez', () {
    expect(
        ModelService.pickUsableId(
            current: 'whisper-tiny', recommended: 'whisper-small', preference: pref, isDownloaded: (_) => true),
        'whisper-tiny');
  });

  test('seçili model yoksa indirilmiş olanlardan en iyisi kendiliğinden etkinleşir', () {
    expect(
        ModelService.pickUsableId(
            current: 'whisper-small',
            recommended: 'whisper-small',
            preference: pref,
            isDownloaded: (id) => id == 'whisper-base' || id == 'whisper-tiny'),
        'whisper-base');
  });

  test('önerilen modeller: güçlü cihazda Turbo, zayıf cihazda Small; ses DFKI', () {
    expect(ModelService.recommendedTtsId, 'tr_TR-dfki-medium');
    expect(ModelService.recommendedSttFor(4000), 'whisper-turbo');
    expect(ModelService.recommendedSttFor(3300), 'whisper-turbo');
    expect(ModelService.recommendedSttFor(2000), 'whisper-small');
    expect(ModelService.recommendedSttFor(null), 'whisper-turbo');
  });

  test('tablette Turbo yalnızca 6 GB ve üstü bellekte önerilir', () {
    expect(ModelService.recommendedSttFor(3700, mobile: true), 'whisper-small');
    expect(ModelService.recommendedSttFor(5600, mobile: true), 'whisper-turbo');
    expect(ModelService.recommendedSttFor(null, mobile: true), 'whisper-small');
    expect(ModelService.sttPreference.first, 'whisper-turbo');
    expect(ModelService.ttsPreference.first, 'tr_TR-dfki-medium');
  });

  test('Kokoro Emre ve Elif listede; Elif, Emre ile aynı modeli kullanır', () {
    final byId = {for (final m in ModelService.availableTtsModels) m.id: m};
    final emre = byId['tr_TR-kokoro-emre']!;
    final elif = byId['tr_TR-kokoro-elif']!;
    expect(emre.isKokoro, isTrue);
    expect(emre.isRawPiper, isFalse);
    expect(emre.isVirtual, isFalse);
    expect(emre.speakerId, 1);
    expect(emre.voiceUrls.length, 2);
    expect(elif.isVirtual, isTrue);
    expect(elif.baseModelId, emre.id);
    expect(elif.speakerId, 0);
    expect(elif.extractedDir, emre.extractedDir);
    expect(byId['tr_TR-ilkiz-medium']!.isRawPiper, isTrue);
    expect(byId['tr_TR-dfki-medium']!.engine, 'vits');
    for (final id in ModelService.ttsPreference) {
      expect(byId.containsKey(id), isTrue, reason: id);
    }
  });
}
