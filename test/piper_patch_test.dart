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

  test('mevcut bilgi alanları okunur, olanlar tekrar eklenmez', () async {
    final dir = await Directory.systemTemp.createTemp('onnxmeta');
    // ir_version (alan 1, varint), producer_name (alan 2), graph (alan 7) ve bir bilgi alanı
    final head = <int>[0x08, 7, 0x12, 3, 0x61, 0x62, 0x63, 0x3A, 4, 1, 2, 3, 4];
    final onnx = File('${dir.path}/m.onnx')
      ..writeAsBytesSync([...head, ...PiperPatch.encodeMetadata({'language': 'Turkish'})]);
    expect(await OnnxMetadata.read(onnx), {'language': 'Turkish'});
    await OnnxMetadata.addOnce(onnx, {'language': 'Türkçe', 'voice': 'tr'});
    expect(await OnnxMetadata.read(onnx), {'language': 'Turkish', 'voice': 'tr'});
    final len = onnx.lengthSync();
    await OnnxMetadata.addOnce(onnx, {'other': 'x'});
    expect(onnx.lengthSync(), len);
    await dir.delete(recursive: true);
  });

  group('Kokoro', () {
    final kcfg = {
      'vocab': {';': 1, ' ': 16, 'h': 50, 'l': 54, 'ɡ': 92},
    };

    test('tokens.txt sözlük sırasıyla ve eSpeak harfleri eşlenmiş', () {
      expect(KokoroPatch.tokensFor(kcfg), '; 1\n  16\nh 50\nl 54\nɡ 92\ng 92\nɫ 54\nʎ 54\nɦ 50\n');
    });

    test('bilgi alanları sherpa-onnx Kokoro motoruna uygun', () {
      final m = KokoroPatch.metadata();
      expect(m['model_type'], 'kokoro');
      expect(m['sample_rate'], '24000');
      expect(m['voice'], 'tr');
      expect(m['style_dim'], '510,1,256');
      expect(m['speaker_names'], 'elif,emre');
      expect(m['version'], '1');
    });

    test('ses dosyaları birleştirilir, bozuk boyut reddedilir', () async {
      final dir = await Directory.systemTemp.createTemp('kokoro');
      final onnx = File('${dir.path}/model.onnx')..writeAsBytesSync([0x08, 7]);
      final cfg = File('${dir.path}/config.json')..writeAsStringSync(jsonEncode(kcfg));
      final a = File('${dir.path}/elif.bin')..writeAsBytesSync(List.filled(KokoroPatch.voiceBytes, 1));
      final b = File('${dir.path}/emre.bin')..writeAsBytesSync(List.filled(KokoroPatch.voiceBytes, 2));
      final out = File('${dir.path}/voices.bin');
      await KokoroPatch.apply(
          onnx: onnx, config: cfg, voices: [a, b], voicesOut: out, tokensOut: File('${dir.path}/tokens.txt'));
      final bytes = out.readAsBytesSync();
      expect(bytes.length, KokoroPatch.voiceBytes * 2);
      expect(bytes.first, 1);
      expect(bytes.last, 2);
      expect((await OnnxMetadata.read(onnx))['model_type'], 'kokoro');
      final bad = File('${dir.path}/bad.bin')..writeAsBytesSync([1, 2, 3]);
      expect(
        () => KokoroPatch.apply(
            onnx: onnx, config: cfg, voices: [bad], voicesOut: out, tokensOut: File('${dir.path}/t.txt')),
        throwsFormatException,
      );
      await dir.delete(recursive: true);
    });
  });
}
