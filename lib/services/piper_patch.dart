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
    final cfg = jsonDecode(await config.readAsString()) as Map<String, dynamic>;
    await OnnxMetadata.addOnce(onnx, metadataFor(cfg));
    await tokensOut.writeAsString(tokensFor(cfg));
  }
}

/// ONNX dosyasının bilgi alanlarını (metadata_props) okur ve ekler.
class OnnxMetadata {
  /// Dosyada zaten bulunan bilgi alanları. Yalnızca en üst düzey alanlar
  /// gezilir; büyük model ağırlıkları okunmadan atlanır.
  static Future<Map<String, String>> read(File onnx) async {
    final raf = await onnx.open();
    final out = <String, String>{};
    try {
      final length = await raf.length();
      var pos = 0;
      while (pos < length) {
        await raf.setPosition(pos);
        final head = await raf.read(20);
        if (head.isEmpty) break;
        var i = 0;
        int varint() {
          var result = 0, shift = 0;
          while (true) {
            if (i >= head.length) throw const FormatException('bozuk ONNX');
            final b = head[i++];
            result |= (b & 0x7f) << shift;
            if (b < 0x80) return result;
            shift += 7;
          }
        }
        final tag = varint();
        final field = tag >> 3;
        final wire = tag & 7;
        if (wire == 0) {
          varint();
          pos += i;
        } else if (wire == 2) {
          final len = varint();
          final start = pos + i;
          if (field == 14) {
            await raf.setPosition(start);
            final entry = decodeEntry(await raf.read(len));
            if (entry != null) out[entry.key] = entry.value;
          }
          pos = start + len;
        } else if (wire == 5) {
          pos += i + 4;
        } else if (wire == 1) {
          pos += i + 8;
        } else {
          throw const FormatException('bozuk ONNX');
        }
      }
    } finally {
      await raf.close();
    }
    return out;
  }

  /// StringStringEntryProto (1: anahtar, 2: değer) çözümü.
  static MapEntry<String, String>? decodeEntry(List<int> bytes) {
    String? key, value;
    var i = 0;
    int varint() {
      var result = 0, shift = 0;
      while (true) {
        final b = bytes[i++];
        result |= (b & 0x7f) << shift;
        if (b < 0x80) return result;
        shift += 7;
      }
    }
    while (i < bytes.length) {
      final tag = varint();
      if (tag & 7 != 2) return null;
      final len = varint();
      final text = utf8.decode(bytes.sublist(i, i + len), allowMalformed: true);
      i += len;
      if (tag >> 3 == 1) key = text;
      if (tag >> 3 == 2) value = text;
    }
    return key == null ? null : MapEntry(key, value ?? '');
  }

  /// Dosyada olmayan alanları sona ekler. Bir kez çalışır (yanına işaret dosyası koyar).
  static Future<void> addOnce(File onnx, Map<String, String> props) async {
    final marker = File('${onnx.path}.sherpa');
    if (marker.existsSync()) return;
    Map<String, String> existing;
    try {
      existing = await read(onnx);
    } catch (_) {
      existing = const {};
    }
    final missing = {
      for (final e in props.entries)
        if (!existing.containsKey(e.key)) e.key: e.value,
    };
    if (missing.isNotEmpty) {
      final raf = await onnx.open(mode: FileMode.append);
      try {
        await raf.writeFrom(PiperPatch.encodeMetadata(missing));
      } finally {
        await raf.close();
      }
    }
    await marker.writeAsString('ok');
  }
}

/// Hugging Face'teki Türkçe Kokoro modelini (empiriolabsai/kokoro-turkish)
/// sherpa-onnx'in Kokoro motoruna uygun hale getirir.
class KokoroPatch {
  /// Sesler bu sırayla voices.bin'e yazılır; konuşmacı numarası bu sıradır.
  static const speakers = ['elif', 'emre'];

  /// Bir sesin stil tablosu: 510 satır x 256 float32.
  static const int voiceBytes = 510 * 256 * 4;

  /// eSpeak'in ürettiği ama modelin sözlüğünde başka harfle yazılan sesler.
  static const extraSymbols = {'g': 'ɡ', 'ɫ': 'l', 'ʎ': 'l', 'ɦ': 'h'};

  static Map<String, String> metadata() => {
        'model_type': 'kokoro',
        'language': 'Turkish',
        'has_espeak': '1',
        'sample_rate': '24000',
        'version': '1',
        'voice': 'tr',
        'style_dim': '510,1,256',
        'n_speakers': '${speakers.length}',
        'speaker_names': speakers.join(','),
        'comment': 'kokoro-turkish (empiriolabsai), Apache-2.0',
      };

  static String tokensFor(Map<String, dynamic> config) {
    final vocab = (config['vocab'] as Map).cast<String, dynamic>();
    final sb = StringBuffer();
    vocab.forEach((symbol, id) => sb.write('$symbol $id\n'));
    extraSymbols.forEach((symbol, same) {
      if (!vocab.containsKey(symbol) && vocab.containsKey(same)) sb.write('$symbol ${vocab[same]}\n');
    });
    return sb.toString();
  }

  static Future<void> apply({
    required File onnx,
    required File config,
    required List<File> voices,
    required File voicesOut,
    required File tokensOut,
  }) async {
    for (final v in voices) {
      if (v.lengthSync() != voiceBytes) throw FormatException('Ses dosyası beklenen boyutta değil: ${v.path}');
    }
    final cfg = jsonDecode(await config.readAsString()) as Map<String, dynamic>;
    await OnnxMetadata.addOnce(onnx, metadata());
    final out = BytesBuilder(copy: false);
    for (final v in voices) {
      out.add(await v.readAsBytes());
    }
    await voicesOut.writeAsBytes(out.toBytes(), flush: true);
    await tokensOut.writeAsString(tokensFor(cfg));
  }
}
