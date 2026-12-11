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
}
