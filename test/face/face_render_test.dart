import 'package:bot_ders/models/face_config.dart';
import 'package:bot_ders/widgets/robot_face.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final presets = FaceConfig.presets();
  for (final emo in [Emotion.neutral, Emotion.happy, Emotion.laughing, Emotion.love, Emotion.sad, Emotion.sleeping, Emotion.surprised, Emotion.thinking, Emotion.music, Emotion.wink, Emotion.listening, Emotion.confused]) {
    testWidgets('face ${emo.name}', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(MaterialApp(
        home: RobotFace(
          config: presets.values.first,
          emotion: emo,
          listening: emo == Emotion.listening,
          mouthLevel: () => emo == Emotion.happy ? 0.6 : 0,
          micLevel: () => 0.5,
        ),
      ));
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(RobotFace), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  presets.forEach((name, cfg) {
    testWidgets('preset $name', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(MaterialApp(home: RobotFace(config: cfg, emotion: Emotion.happy, mouthLevel: () => 0.5)));
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(RobotFace), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  final variants = <String, FaceConfig Function(FaceConfig)>{
    for (final p in FaceConfig.particleLabels.keys) 'süs $p': (c) => c..particles = p,
    for (final a in FaceConfig.accessoryLabels.keys) 'aksesuar $a': (c) => c..accessory = a,
    for (final b in FaceConfig.bgStyleLabels.keys) 'arka plan $b': (c) => c..bgStyle = b,
    'çerçeve ve çizgi': (c) => c
      ..frame = true
      ..eyeOutline = true
      ..vignette = true,
    'ters ve küçük': (c) => c
      ..flip = true
      ..faceScale = 0.6
      ..faceOffsetX = 0.3
      ..faceOffsetY = -0.3,
    'duygu renkleri': (c) => c
      ..emotionColors = true
      ..expressionStrength = 1.6,
    'gece': (c) => (c
          ..autoNight = true
          ..nightStart = '00:00'
          ..nightEnd = '23:59')
        .forTime(DateTime(2026, 1, 1, 12)),
  };
  variants.forEach((name, make) {
    for (final party in [false, true]) {
      testWidgets('çizim $name${party ? ' (parti)' : ''}', (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        final cfg = make(FaceConfig());
        await tester.pumpWidget(MaterialApp(
          home: RobotFace(
            config: cfg,
            emotion: Emotion.happy,
            party: party,
            mouthLevel: () => 0.4,
            gazeTarget: () => const Offset(0.8, -0.5),
          ),
        ));
        for (int i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}
