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

  test('önerilen modeller: güçlü cihazda Turbo, zayıf cihazda Small; ses Fettah', () {
    expect(ModelService.recommendedTtsId, 'tr_TR-fettah-medium');
    expect(ModelService.recommendedSttFor(4000), 'whisper-turbo');
    expect(ModelService.recommendedSttFor(3300), 'whisper-turbo');
    expect(ModelService.recommendedSttFor(2000), 'whisper-small');
    expect(ModelService.recommendedSttFor(null), 'whisper-turbo');
    expect(ModelService.sttPreference.first, 'whisper-turbo');
    expect(ModelService.ttsPreference.first, 'tr_TR-fettah-medium');
  });
}
