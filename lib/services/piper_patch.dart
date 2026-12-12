import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Hugging Face'teki ham Piper seslerini (model.onnx + model.onnx.json)
/// sherpa-onnx'in okuyabileceği hale getirir: modele gerekli bilgi
/// alanlarını ekler ve tokens.txt dosyasını yazar.
class PiperPatch {
  /// sherpa-onnx'in Piper (VITS) modelinde aradığı bilgi alanları.
  static Map<String, String> metadataFor(Map<String, dynamic> config) {
    final audio = (config['audio'] as Map?) ?? const {};
    final espeak = (config['espeak'] as Map?) ?? const {};
    final lang = (config['language'] as Map?) ?? const {};
    return {
      'model_type': 'vits',
      'comment': 'piper',
      'language': (lang['name_english'] ?? 'Turkish').toString(),
      'voice': (espeak['voice'] ?? 'tr').toString(),
      'has_espeak': '1',
      'n_speakers': '${config['num_speakers'] ?? 1}',
      'sample_rate': '${audio['sample_rate'] ?? 22050}',
      'version': '1',
      'has_g2pw': '0',
    };
  }

  /// ONNX ModelProto'nun 14. alanı (metadata_props) olarak kodlanmış baytlar.
  /// Protobuf'ta tekrarlanan alanlar mesajın sonuna eklenebilir.
  static Uint8List encodeMetadata(Map<String, String> props) {
    final out = BytesBuilder();
    for (final e in props.entries) {
      final entry = BytesBuilder();
      _field(entry, 1, utf8.encode(e.key));
      _field(entry, 2, utf8.encode(e.value));
      _field(out, 14, entry.toBytes());
    }
    return out.toBytes();
  }

  static void _field(BytesBuilder b, int number, List<int> bytes) {
    _varint(b, (number << 3) | 2);
    _varint(b, bytes.length);
    b.add(bytes);
  }

  static void _varint(BytesBuilder b, int v) {
    while (v >= 0x80) {
      b.addByte((v & 0x7f) | 0x80);
      v >>= 7;
    }
    b.addByte(v);
  }

  /// phoneme_id_map'ten "sembol id" satırları (dosyadaki sırayla).
  static String tokensFor(Map<String, dynamic> config) {
    final map = config['phoneme_id_map'] as Map<String, dynamic>;
    final sb = StringBuffer();
    map.forEach((symbol, ids) {
      final id = ids is List ? ids.first : ids;
      sb.write('$symbol $id\n');
    });
    return sb.toString();
  }

  /// Modeli yerinde düzeltir ve tokens.txt yazar. İki kez çalışırsa
  /// ikinci seferde bir şey yapmaz.
  static Future<void> apply({
    required File onnx,
    required File config,
    required File tokensOut,
  }) async {
    final marker = File('${onnx.path}.sherpa');
    final cfg = jsonDecode(await config.readAsString()) as Map<String, dynamic>;
    if (!marker.existsSync()) {
      final raf = await onnx.open(mode: FileMode.append);
      try {
        await raf.writeFrom(encodeMetadata(metadataFor(cfg)));
      } finally {
        await raf.close();
      }
      await marker.writeAsString('ok');
    }
    await tokensOut.writeAsString(tokensFor(cfg));
  }
}
