import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/models/face_config.dart';
import 'package:bot_ders/services/audio_prep.dart';
import 'package:bot_ders/services/text_matcher.dart';
import 'package:bot_ders/widgets/robot_face.dart';
import 'package:flutter_test/flutter_test.dart';

Float32List tone(double sec, double amp, {int sr = 16000}) {
  final n = (sec * sr).round();
  return Float32List.fromList(List.generate(n, (i) => amp * math.sin(2 * math.pi * 220 * i / sr)));
}

Float32List concat(List<Float32List> parts) {
  final out = <double>[];
  for (final p in parts) {
    out.addAll(p);
  }
  return Float32List.fromList(out);
}

double peak(Float32List x) => x.fold(0.0, (m, v) => math.max(m, v.abs()));

void main() {
  group('AudioPrep', () {
    test('uzun sessizlik kırpılır, konuşma korunur', () {
      final x = concat([tone(3, 0.0005), tone(1, 0.1), tone(3, 0.0005)]);
      final y = AudioPrep.prepare(x, 16000);
      final sec = y.length / 16000;
      expect(sec, lessThan(3.0));
      expect(sec, greaterThan(1.0));
    });

    test('kısık ses yükseltilir, yüksek ses kısılmaz', () {
      final quiet = AudioPrep.prepare(concat([tone(0.5, 0.001), tone(1, 0.05), tone(0.5, 0.001)]), 16000);
      expect(peak(quiet), closeTo(0.6, 0.05)); // ×12 sınırı
      final loud = AudioPrep.prepare(concat([tone(0.5, 0.001), tone(1, 0.95), tone(0.5, 0.001)]), 16000);
      expect(peak(loud), greaterThanOrEqualTo(0.9));
    });

    test('boş ses hata vermez', () {
      expect(() => AudioPrep.prepare(Float32List(0), 16000), returnsNormally);
    });

    test('perde kaydırma uzunluğu değiştirir', () {
      final x = tone(1, 0.5);
      expect(AudioPrep.shiftPitch(x, 1.0).length, x.length);
      expect(AudioPrep.shiftPitch(x, 1.25).length, closeTo(x.length / 1.25, 2));
    });
  });

  group('FaceLayout', () {
    for (final size in const [Size(1280, 800), Size(800, 1280), Size(2560, 1080), Size(640, 480), Size(1920, 1200)]) {
      test('yüz ekrana sığar ve dinleme şeridine değmez: $size', () {
        final l = FaceLayout.compute(size, FaceConfig(), bottomReserve: 140);
        final screen = Offset.zero & size;
        expect(screen.contains(l.face.topLeft), isTrue);
        expect(l.face.right, lessThanOrEqualTo(size.width + 0.01));
        expect(l.face.bottom, lessThanOrEqualTo(l.indicator.top + 0.01));
        expect(l.face.width / l.face.height, lessThanOrEqualTo(FaceLayout.maxAspect + 0.01));
      });
    }
  });

  test('eş anlamlı sözler aynı köke iner', () {
    String c(String s) => TextMatcher.canonical(TextMatcher.normalize(s));
    expect(c('müziği kapat'), c('şarkıyı durdur'));
    expect(c('fıkra anlat'), c('şaka anlat'));
  });

  test('yeni ayarlar JSON gidiş-dönüşte korunur', () {
    final p = BotProfile.fromJson(
        jsonDecode(File('profiles/izcan_profil.json').readAsStringSync()) as Map<String, dynamic>);
    p.face.mouthSmile = 1.6;
    p.face.mouthGlow = true;
    p.face.mouthOffsetX = -0.1;
    p.conversation.silenceMs = 2200;
    p.conversation.voicePitch = 1.15;
    p.conversation.micAdaptive = false;
    p.games.repeatAfterSec = 30;
    p.games.idleExitSec = 120;
    final again = BotProfile.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(again.face.mouthSmile, 1.6);
    expect(again.face.mouthGlow, isTrue);
    expect(again.face.mouthOffsetX, -0.1);
    expect(again.conversation.silenceMs, 2200);
    expect(again.conversation.voicePitch, 1.15);
    expect(again.conversation.micAdaptive, isFalse);
    expect(again.games.repeatAfterSec, 30);
    expect(again.games.idleExitSec, 120);
    expect(again.conversation.askRepeatPhrases, isNotEmpty);
    expect(again.games.repeatWords, isNotEmpty);
  });

  test('değerler sınırlarına çekilir', () {
    final c = ConversationSettings.fromJson({'silenceMs': 50, 'voicePitch': 3.0, 'maxListenSec': 999});
    expect(c.silenceMs, 600);
    expect(c.voicePitch, 1.3);
    expect(c.maxListenSec, 60);
  });
}
