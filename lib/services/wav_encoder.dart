import 'dart:typed_data';

/// Konuşma sesini 16 bit PCM WAV dosyası baytlarına çevirir.
/// Saf Dart'tır; yerel kütüphane gerektirmez, her isolate'te çalışır.
Uint8List encodeWav(Float32List samples, int sampleRate) {
  const channels = 1;
  const bits = 16;
  final dataLen = samples.length * 2;
  final b = ByteData(44 + dataLen);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  b.setUint32(4, 36 + dataLen, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, channels, Endian.little);
  b.setUint32(24, sampleRate, Endian.little);
  b.setUint32(28, sampleRate * channels * bits ~/ 8, Endian.little);
  b.setUint16(32, channels * bits ~/ 8, Endian.little);
  b.setUint16(34, bits, Endian.little);
  str(36, 'data');
  b.setUint32(40, dataLen, Endian.little);
  var o = 44;
  for (final s in samples) {
    final v = (s.isNaN ? 0.0 : s.clamp(-1.0, 1.0)) * 32767;
    b.setInt16(o, v.round(), Endian.little);
    o += 2;
  }
  return b.buffer.asUint8List();
}
