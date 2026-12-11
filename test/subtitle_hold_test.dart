import 'package:bot_ders/models/subtitle_hold.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2026, 12, 11, 10);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  String up(SubtitleHold h, String live, int ms, {bool speech = true, double linger = 4, bool read = true}) =>
      h.update(live, isSpeech: speech, now: at(ms), lingerSeconds: linger, readTime: read);

  test('konuşma bitince altyazı bekleme süresi kadar kalır', () {
    final h = SubtitleHold();
    expect(up(h, 'Merhaba', 0, read: false), 'Merhaba');
    expect(up(h, '', 1000, read: false), 'Merhaba');
    expect(up(h, '', 4900, read: false), 'Merhaba');
    expect(up(h, '', 5000, read: false), '');
  });

  test('uzun cümle okuma süresi dolana kadar kalır', () {
    final h = SubtitleHold();
    final long = 'a' * 200; // 1200 + 200*75 = 16200 ms
    up(h, long, 0, linger: 1);
    expect(up(h, '', 2000, linger: 1), long);
    expect(up(h, '', 16000, linger: 1), long);
    expect(up(h, '', 16300, linger: 1), '');
  });

  test('yeni cümle eskisini hemen değiştirir', () {
    final h = SubtitleHold();
    up(h, 'Birinci', 0);
    up(h, '', 500);
    expect(up(h, 'İkinci', 800), 'İkinci');
  });

  test('şarkı adı beklemez, süre 0 ise hemen kalkar', () {
    final h = SubtitleHold();
    up(h, '♪ Marş ♪', 0, speech: false);
    expect(up(h, '', 100, speech: false), '');
    up(h, 'Selam', 200);
    expect(up(h, '', 300, linger: 0, read: false), '');
  });

  test('kalan süre zamanlayıcı için doğru hesaplanır', () {
    final h = SubtitleHold();
    up(h, 'Selam', 0, read: false);
    expect(h.remaining(at(10)), isNull);
    up(h, '', 1000, read: false);
    expect(h.remaining(at(1000)), const Duration(seconds: 4));
  });
}
