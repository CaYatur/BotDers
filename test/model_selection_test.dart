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

  test('önerilen modeller en iyi ses tanıma ve standart Türkçe ses', () {
    expect(ModelService.recommendedSttId, 'whisper-small');
    expect(ModelService.recommendedTtsId, 'tr_TR-dfki-medium');
  });
}
