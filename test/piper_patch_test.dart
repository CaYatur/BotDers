import 'dart:convert';
import 'dart:io';

import 'package:bot_ders/services/piper_patch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final config = {
    'audio': {'sample_rate': 22050},
    'espeak': {'voice': 'tr'},
    'language': {'name_english': 'Turkish'},
    'num_speakers': 1,
    'phoneme_id_map': {
      ' ': [3],
      '!': [4],
      'a': [14, 99],
    },
  };

  test('tokens.txt sırası ve ilk kimlik', () {
    expect(PiperPatch.tokensFor(config), '  3\n! 4\na 14\n');
  });

  test('bilgi alanları sherpa-onnx için doğru', () {
    final m = PiperPatch.metadataFor(config);
    expect(m['model_type'], 'vits');
    expect(m['comment'], 'piper');
    expect(m['voice'], 'tr');
    expect(m['has_espeak'], '1');
    expect(m['sample_rate'], '22050');
    expect(m['n_speakers'], '1');
  });

  test('protobuf kodlaması (alan 14, anahtar 1, değer 2)', () {
    final b = PiperPatch.encodeMetadata({'ab': 'c'});
    // 0x72 = alan 14 / uzunluk; içerik: 0x0A 2 'a' 'b' 0x12 1 'c'
    expect(b, [0x72, 7, 0x0A, 2, 0x61, 0x62, 0x12, 1, 0x63]);
  });

  test('apply iki kez çalışınca modele bir kez ekler', () async {
    final dir = await Directory.systemTemp.createTemp('piper');
    final onnx = File('${dir.path}/m.onnx')..writeAsBytesSync([1, 2, 3]);
    final cfg = File('${dir.path}/m.onnx.json')..writeAsStringSync(jsonEncode(config));
    final tokens = File('${dir.path}/tokens.txt');
    await PiperPatch.apply(onnx: onnx, config: cfg, tokensOut: tokens);
    final len = onnx.lengthSync();
    expect(len, greaterThan(3));
    await PiperPatch.apply(onnx: onnx, config: cfg, tokensOut: tokens);
    expect(onnx.lengthSync(), len);
    expect(tokens.readAsStringSync(), '  3\n! 4\na 14\n');
    await dir.delete(recursive: true);
  });
}
