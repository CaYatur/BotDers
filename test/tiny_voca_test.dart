import 'package:bot_ders/services/model_service.dart';
import 'package:bot_ders/services/tiny_voca.dart';
import 'package:flutter_test/flutter_test.dart';

String ipa(String w) {
  final (p, s) = TinyVocaFrontend.word(w);
  return [for (var i = 0; i < p.length; i++) s[i] == 1 ? 'ˈ${p[i]}' : p[i]].join(' ');
}

void main() {
  test('harfler ses birimine döner', () {
    expect(ipa('çocuk'), 'tʃ o dʒ ˈu k');
    expect(ipa('şeker'), 'ʃ e c ˈe r');
    expect(ipa('kalem'), 'k a l ˈe m');
    expect(ipa('okul'), 'o k ˈu ɫ');
    expect(ipa('dağ'), 'd ˈaː');
    expect(ipa('öğretmen'), 'øː r e t m ˈe n');
    expect(ipa('gül'), 'ɟ ˈy l');
    expect(ipa('kâğıt'), 'c aː ɯ t'.replaceFirst('ɯ', 'ˈɯ'));
    expect(ipa('anne'), 'ˈa n n e');
    expect(ipa('geliyor'), 'ɟ e l ˈi j o r');
    expect(ipa('mi'), 'm i');
  });

  test('cümle başı, kelime arası ve duraklar', () {
    final r = TinyVocaFrontend.phonemize('Gel, kitap okuyalım.')!;
    expect(r.$1.first, '<bos>');
    expect(r.$1.last, '<eos>');
    expect(r.$1.join(' '), '<bos> ɟ e l , c i t a p <sp> o k u j a ɫ ɯ m . <eos>');
    expect(r.$2.length, r.$1.length);
    expect(TinyVocaFrontend.phonemize('...'), isNull);
    // sayılar yazıya döner
    expect(TinyVocaFrontend.phonemize('3 kedi')!.$1.contains('y'), isTrue);
  });

  test('uzun metin cümlelere bölünür ve 500 birimi geçmez', () {
    final long = List.filled(80, 'bugün okulda çok güzel bir gün geçirdik').join(' ');
    final u = TinyVocaFrontend.utterances('Merhaba. $long');
    expect(u.length, greaterThan(2));
    for (final (ids, stress) in u) {
      expect(ids.length, lessThanOrEqualTo(TinyVocaFrontend.maxTokens));
      expect(stress.length, ids.length);
      expect(ids.every((i) => i >= 0 && i < TinyVocaFrontend.symbols.length), isTrue);
    }
    expect(TinyVocaFrontend.symbols.length, 51);
  });

  test('Tiny-Voca ses listesinde, kendi motoruyla', () {
    final m = ModelService.availableTtsModels.firstWhere((m) => m.id == 'tr_TR-tiny-voca');
    expect(m.isLetterVoice, isTrue);
    expect(m.files.keys, ['model.onnx']);
    final e = ModelService.availableTtsModels.firstWhere((m) => m.id == 'tr_TR-tiny-voca-erkek');
    expect(e.speakerId, 0);
    expect(m.speakerId, 1);
    expect(ModelService.recommendedTtsId, 'tr_TR-dfki-medium');
  });
}
