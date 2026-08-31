import 'dart:math';
import 'package:flutter/material.dart';
import '../services/voice_service.dart';

enum MascotType { robot, cat, owl, alien }

class MascotWidget extends StatefulWidget {
  final VoiceState voiceState;
  final double size;
  final MascotType mascotType;
  final bool headOnly;

  const MascotWidget({
    super.key,
    required this.voiceState,
    this.size = 250,
    this.mascotType = MascotType.robot,
    this.headOnly = false,
  });

  @override
  State<MascotWidget> createState() => _MascotWidgetState();
}

class _MascotWidgetState extends State<MascotWidget> with TickerProviderStateMixin {
  late AnimationController _idleController;
  late AnimationController _blinkController;
  late AnimationController _mouthController;
  late AnimationController _bounceController;
  late AnimationController _antennaController;

  late Animation<double> _idleAnimation;
  late Animation<double> _blinkAnimation;
  late Animation<double> _mouthAnimation;
  late Animation<double> _bounceAnimation;
  late Animation<double> _antennaAnimation;

  // ignore: unused_field
  bool _isBlinking = false;

  @override
  void initState() {
    super.initState();

    // Idle floating animation
    _idleController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    )..repeat(reverse: true);
    _idleAnimation = Tween<double>(begin: -5, end: 5).animate(
      CurvedAnimation(parent: _idleController, curve: Curves.easeInOut),
    );

    // Blink animation
    _blinkController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _blinkAnimation = Tween<double>(begin: 1.0, end: 0.1).animate(_blinkController);
    _startBlinking();

    // Mouth animation for speaking
    _mouthController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    _mouthAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _mouthController, curve: Curves.easeInOut),
    );

    // Bounce animation
    _bounceController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _bounceAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _bounceController, curve: Curves.elasticOut),
    );

    // Antenna glow animation
    _antennaController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    )..repeat(reverse: true);
    _antennaAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _antennaController, curve: Curves.easeInOut),
    );
  }

  void _startBlinking() {
    Future.delayed(Duration(milliseconds: 2000 + Random().nextInt(3000)), () {
      if (!mounted) return;
      setState(() => _isBlinking = true);
      _blinkController.forward().then((_) {
        _blinkController.reverse().then((_) {
          if (mounted) {
            setState(() => _isBlinking = false);
            // Sometimes double blink
            if (Random().nextBool()) {
              Future.delayed(const Duration(milliseconds: 100), () {
                if (!mounted) return;
                setState(() => _isBlinking = true);
                _blinkController.forward().then((_) {
                  _blinkController.reverse().then((_) {
                    if (mounted) setState(() => _isBlinking = false);
                  });
                });
              });
            }
            _startBlinking();
          }
        });
      });
    });
  }

  @override
  void didUpdateWidget(MascotWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.voiceState != oldWidget.voiceState) {
      if (widget.voiceState == VoiceState.speaking) {
        _mouthController.repeat(reverse: true);
        _bounceController.forward(from: 0);
      } else {
        _mouthController.stop();
        _mouthController.value = 0;
      }

      if (widget.voiceState == VoiceState.listening) {
        _antennaController.duration = const Duration(milliseconds: 400);
      } else {
        _antennaController.duration = const Duration(milliseconds: 800);
      }
    }
  }

  @override
  void dispose() {
    _idleController.dispose();
    _blinkController.dispose();
    _mouthController.dispose();
    _bounceController.dispose();
    _antennaController.dispose();
    super.dispose();
  }

  CustomPainter _getMascotPainter() {
    final params = (
      blinkValue: _blinkAnimation.value,
      mouthValue: _mouthAnimation.value,
      antennaGlow: _antennaAnimation.value,
      isSpeaking: widget.voiceState == VoiceState.speaking,
      isListening: widget.voiceState == VoiceState.listening,
    );
    switch (widget.mascotType) {
      case MascotType.robot:
        if (widget.headOnly) {
          return _RobotHeadPainter(
            blinkValue: params.blinkValue, mouthValue: params.mouthValue,
            antennaGlow: params.antennaGlow, isSpeaking: params.isSpeaking,
            isListening: params.isListening,
          );
        }
        return _RobotPainter(
          blinkValue: params.blinkValue, mouthValue: params.mouthValue,
          antennaGlow: params.antennaGlow, isSpeaking: params.isSpeaking,
          isListening: params.isListening,
        );
      case MascotType.cat:
        return _CatPainter(
          blinkValue: params.blinkValue, mouthValue: params.mouthValue,
          antennaGlow: params.antennaGlow, isSpeaking: params.isSpeaking,
          isListening: params.isListening,
        );
      case MascotType.owl:
        return _OwlPainter(
          blinkValue: params.blinkValue, mouthValue: params.mouthValue,
          antennaGlow: params.antennaGlow, isSpeaking: params.isSpeaking,
          isListening: params.isListening,
        );
      case MascotType.alien:
        return _AlienPainter(
          blinkValue: params.blinkValue, mouthValue: params.mouthValue,
          antennaGlow: params.antennaGlow, isSpeaking: params.isSpeaking,
          isListening: params.isListening,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _idleAnimation,
        _blinkAnimation,
        _mouthAnimation,
        _bounceAnimation,
        _antennaAnimation,
      ]),
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _idleAnimation.value),
          child: Transform.scale(
            scale: _bounceAnimation.value,
            child: SizedBox(
              width: widget.size,
              height: widget.size + 30,
              child: CustomPaint(
                painter: _getMascotPainter(),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RobotPainter extends CustomPainter {
  final double blinkValue;
  final double mouthValue;
  final double antennaGlow;
  final bool isSpeaking;
  final bool isListening;

  _RobotPainter({
    required this.blinkValue,
    required this.mouthValue,
    required this.antennaGlow,
    required this.isSpeaking,
    required this.isListening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2 + 10;
    final scale = size.width / 250;

    // Shadow
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(centerX, centerY + 90 * scale),
        width: 120 * scale,
        height: 20 * scale,
      ),
      Paint()..color = Colors.black.withOpacity(0.15),
    );

    // Body
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(centerX, centerY + 30 * scale), width: 100 * scale, height: 80 * scale),
      Radius.circular(20 * scale),
    );
    canvas.drawRRect(bodyRect, Paint()..color = const Color(0xFF4FC3F7));
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = const Color(0xFF0288D1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * scale,
    );

    // Body detail - chest circle
    canvas.drawCircle(
      Offset(centerX, centerY + 25 * scale),
      12 * scale,
      Paint()..color = const Color(0xFFFFEB3B),
    );
    canvas.drawCircle(
      Offset(centerX, centerY + 25 * scale),
      8 * scale,
      Paint()..color = const Color(0xFFFF9800),
    );

    // Arms
    final armPaint = Paint()
      ..color = const Color(0xFF4FC3F7)
      ..strokeWidth = 12 * scale
      ..strokeCap = StrokeCap.round;
    // Left arm
    canvas.drawLine(
      Offset(centerX - 50 * scale, centerY + 15 * scale),
      Offset(centerX - 70 * scale, centerY + 45 * scale),
      armPaint,
    );
    // Right arm
    canvas.drawLine(
      Offset(centerX + 50 * scale, centerY + 15 * scale),
      Offset(centerX + 70 * scale, centerY + 45 * scale),
      armPaint,
    );

    // Hands
    canvas.drawCircle(
      Offset(centerX - 70 * scale, centerY + 48 * scale),
      8 * scale,
      Paint()..color = const Color(0xFFE0E0E0),
    );
    canvas.drawCircle(
      Offset(centerX + 70 * scale, centerY + 48 * scale),
      8 * scale,
      Paint()..color = const Color(0xFFE0E0E0),
    );

    // Legs
    final legPaint = Paint()
      ..color = const Color(0xFF4FC3F7)
      ..strokeWidth = 10 * scale
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(centerX - 20 * scale, centerY + 70 * scale),
      Offset(centerX - 25 * scale, centerY + 90 * scale),
      legPaint,
    );
    canvas.drawLine(
      Offset(centerX + 20 * scale, centerY + 70 * scale),
      Offset(centerX + 25 * scale, centerY + 90 * scale),
      legPaint,
    );

    // Feet
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(centerX - 28 * scale, centerY + 93 * scale), width: 22 * scale, height: 10 * scale),
        Radius.circular(5 * scale),
      ),
      Paint()..color = const Color(0xFF0288D1),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(centerX + 28 * scale, centerY + 93 * scale), width: 22 * scale, height: 10 * scale),
        Radius.circular(5 * scale),
      ),
      Paint()..color = const Color(0xFF0288D1),
    );

    // Head
    final headRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(centerX, centerY - 35 * scale), width: 110 * scale, height: 90 * scale),
      Radius.circular(25 * scale),
    );
    canvas.drawRRect(headRect, Paint()..color = const Color(0xFF4FC3F7));
    canvas.drawRRect(
      headRect,
      Paint()
        ..color = const Color(0xFF0288D1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * scale,
    );

    // Face plate
    final facePlate = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(centerX, centerY - 30 * scale), width: 90 * scale, height: 60 * scale),
      Radius.circular(15 * scale),
    );
    canvas.drawRRect(facePlate, Paint()..color = const Color(0xFFE3F2FD));

    // Eyes
    final eyeY = centerY - 38 * scale;
    final eyeRadius = 14 * scale;
    final pupilRadius = 7 * scale;

    // Eye whites
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(centerX - 22 * scale, eyeY),
        width: eyeRadius * 2,
        height: eyeRadius * 2 * blinkValue,
      ),
      Paint()..color = Colors.white,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(centerX + 22 * scale, eyeY),
        width: eyeRadius * 2,
        height: eyeRadius * 2 * blinkValue,
      ),
      Paint()..color = Colors.white,
    );

    // Eye outlines
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(centerX - 22 * scale, eyeY),
        width: eyeRadius * 2,
        height: eyeRadius * 2 * blinkValue,
      ),
      Paint()
        ..color = const Color(0xFF0288D1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * scale,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(centerX + 22 * scale, eyeY),
        width: eyeRadius * 2,
        height: eyeRadius * 2 * blinkValue,
      ),
      Paint()
        ..color = const Color(0xFF0288D1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * scale,
    );

    // Pupils (only show when not fully blinking)
    if (blinkValue > 0.3) {
      canvas.drawCircle(
        Offset(centerX - 22 * scale, eyeY),
        pupilRadius * blinkValue,
        Paint()..color = const Color(0xFF1565C0),
      );
      canvas.drawCircle(
        Offset(centerX + 22 * scale, eyeY),
        pupilRadius * blinkValue,
        Paint()..color = const Color(0xFF1565C0),
      );

      // Eye shine
      canvas.drawCircle(
        Offset(centerX - 18 * scale, eyeY - 3 * scale),
        3 * scale,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        Offset(centerX + 26 * scale, eyeY - 3 * scale),
        3 * scale,
        Paint()..color = Colors.white,
      );
    }

    // Cheeks (blush)
    canvas.drawCircle(
      Offset(centerX - 38 * scale, centerY - 22 * scale),
      8 * scale,
      Paint()..color = const Color(0xFFFF8A80).withOpacity(0.5),
    );
    canvas.drawCircle(
      Offset(centerX + 38 * scale, centerY - 22 * scale),
      8 * scale,
      Paint()..color = const Color(0xFFFF8A80).withOpacity(0.5),
    );

    // Mouth
    final mouthY = centerY - 15 * scale;
    if (isSpeaking) {
      // Animated speaking mouth
      final mouthHeight = 8 * scale * mouthValue;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(centerX, mouthY),
          width: 25 * scale,
          height: mouthHeight,
        ),
        Paint()..color = const Color(0xFFE91E63),
      );
      // Tongue hint when mouth is open
      if (mouthValue > 0.6) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(centerX, mouthY + 2 * scale),
            width: 12 * scale,
            height: mouthHeight * 0.4,
          ),
          Paint()..color = const Color(0xFFFF5252),
        );
      }
    } else if (isListening) {
      // O-shaped mouth for listening
      canvas.drawCircle(
        Offset(centerX, mouthY),
        6 * scale,
        Paint()..color = const Color(0xFFE91E63),
      );
    } else {
      // Happy smile
      final smilePath = Path()
        ..moveTo(centerX - 15 * scale, mouthY - 2 * scale)
        ..quadraticBezierTo(centerX, mouthY + 10 * scale, centerX + 15 * scale, mouthY - 2 * scale);
      canvas.drawPath(
        smilePath,
        Paint()
          ..color = const Color(0xFFE91E63)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * scale
          ..strokeCap = StrokeCap.round,
      );
    }

    // Antenna
    final antennaBaseY = centerY - 80 * scale;
    canvas.drawLine(
      Offset(centerX, antennaBaseY + 5 * scale),
      Offset(centerX, antennaBaseY - 15 * scale),
      Paint()
        ..color = const Color(0xFF0288D1)
        ..strokeWidth = 3 * scale
        ..strokeCap = StrokeCap.round,
    );

    // Antenna ball with glow
    final antennaColor = isListening
        ? Color.lerp(const Color(0xFFFF5722), const Color(0xFFFFEB3B), antennaGlow)!
        : Color.lerp(const Color(0xFF4CAF50), const Color(0xFF8BC34A), antennaGlow)!;

    // Glow effect
    canvas.drawCircle(
      Offset(centerX, antennaBaseY - 15 * scale),
      10 * scale * (0.8 + 0.2 * antennaGlow),
      Paint()..color = antennaColor.withOpacity(0.3),
    );
    canvas.drawCircle(
      Offset(centerX, antennaBaseY - 15 * scale),
      7 * scale,
      Paint()..color = antennaColor,
    );
    // Antenna shine
    canvas.drawCircle(
      Offset(centerX - 2 * scale, antennaBaseY - 17 * scale),
      2 * scale,
      Paint()..color = Colors.white.withOpacity(0.7),
    );

    // Ears
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(centerX - 58 * scale, centerY - 35 * scale), width: 10 * scale, height: 25 * scale),
        Radius.circular(5 * scale),
      ),
      Paint()..color = const Color(0xFF0288D1),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(centerX + 58 * scale, centerY - 35 * scale), width: 10 * scale, height: 25 * scale),
        Radius.circular(5 * scale),
      ),
      Paint()..color = const Color(0xFF0288D1),
    );
  }

  @override
  bool shouldRepaint(covariant _RobotPainter oldDelegate) {
    return blinkValue != oldDelegate.blinkValue ||
        mouthValue != oldDelegate.mouthValue ||
        antennaGlow != oldDelegate.antennaGlow ||
        isSpeaking != oldDelegate.isSpeaking ||
        isListening != oldDelegate.isListening;
  }
}

// ========== Robot Head Only ==========
class _RobotHeadPainter extends CustomPainter {
  final double blinkValue;
  final double mouthValue;
  final double antennaGlow;
  final bool isSpeaking;
  final bool isListening;

  _RobotHeadPainter({
    required this.blinkValue,
    required this.mouthValue,
    required this.antennaGlow,
    required this.isSpeaking,
    required this.isListening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2 + 15;
    final scale = size.width / 250;

    // Shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(centerX, centerY + 60 * scale), width: 130 * scale, height: 20 * scale),
      Paint()..color = Colors.black.withOpacity(0.1),
    );

    // Head (bigger for head-only mode)
    final headRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(centerX, centerY), width: 160 * scale, height: 130 * scale),
      Radius.circular(35 * scale),
    );
    canvas.drawRRect(headRect, Paint()..color = const Color(0xFF4FC3F7));
    canvas.drawRRect(headRect, Paint()
      ..color = const Color(0xFF0288D1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * scale);

    // Face plate
    final facePlate = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(centerX, centerY + 5 * scale), width: 130 * scale, height: 90 * scale),
      Radius.circular(20 * scale),
    );
    canvas.drawRRect(facePlate, Paint()..color = const Color(0xFFE3F2FD));

    // Eyes
    final eyeY = centerY - 10 * scale;
    final eyeRadius = 20 * scale;
    final pupilRadius = 10 * scale;

    for (final side in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(centerX + side * 30 * scale, eyeY),
            width: eyeRadius * 2, height: eyeRadius * 2 * blinkValue),
        Paint()..color = Colors.white,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(centerX + side * 30 * scale, eyeY),
            width: eyeRadius * 2, height: eyeRadius * 2 * blinkValue),
        Paint()..color = const Color(0xFF0288D1)..style = PaintingStyle.stroke..strokeWidth = 2 * scale,
      );
      if (blinkValue > 0.3) {
        canvas.drawCircle(Offset(centerX + side * 30 * scale, eyeY), pupilRadius * blinkValue,
            Paint()..color = const Color(0xFF1565C0));
        canvas.drawCircle(Offset(centerX + side * 25 * scale, eyeY - 4 * scale), 4 * scale,
            Paint()..color = Colors.white);
      }
    }

    // Cheeks
    canvas.drawCircle(Offset(centerX - 52 * scale, centerY + 8 * scale), 10 * scale,
        Paint()..color = const Color(0xFFFF8A80).withOpacity(0.5));
    canvas.drawCircle(Offset(centerX + 52 * scale, centerY + 8 * scale), 10 * scale,
        Paint()..color = const Color(0xFFFF8A80).withOpacity(0.5));

    // Mouth
    final mouthY = centerY + 22 * scale;
    if (isSpeaking) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(centerX, mouthY), width: 30 * scale, height: 10 * scale * mouthValue),
        Paint()..color = const Color(0xFFE91E63),
      );
    } else if (isListening) {
      canvas.drawCircle(Offset(centerX, mouthY), 8 * scale, Paint()..color = const Color(0xFFE91E63));
    } else {
      final smilePath = Path()
        ..moveTo(centerX - 20 * scale, mouthY - 2 * scale)
        ..quadraticBezierTo(centerX, mouthY + 14 * scale, centerX + 20 * scale, mouthY - 2 * scale);
      canvas.drawPath(smilePath, Paint()
        ..color = const Color(0xFFE91E63)..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * scale..strokeCap = StrokeCap.round);
    }

    // Antenna
    final antennaBaseY = centerY - 65 * scale;
    canvas.drawLine(
      Offset(centerX, antennaBaseY + 5 * scale),
      Offset(centerX, antennaBaseY - 20 * scale),
      Paint()..color = const Color(0xFF0288D1)..strokeWidth = 3.5 * scale..strokeCap = StrokeCap.round,
    );
    final antennaColor = isListening
        ? Color.lerp(const Color(0xFFFF5722), const Color(0xFFFFEB3B), antennaGlow)!
        : Color.lerp(const Color(0xFF4CAF50), const Color(0xFF8BC34A), antennaGlow)!;
    canvas.drawCircle(Offset(centerX, antennaBaseY - 20 * scale), 12 * scale * (0.8 + 0.2 * antennaGlow),
        Paint()..color = antennaColor.withOpacity(0.3));
    canvas.drawCircle(Offset(centerX, antennaBaseY - 20 * scale), 9 * scale,
        Paint()..color = antennaColor);
    canvas.drawCircle(Offset(centerX - 3 * scale, antennaBaseY - 23 * scale), 3 * scale,
        Paint()..color = Colors.white.withOpacity(0.7));

    // Ears
    for (final side in [-1.0, 1.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(centerX + side * 84 * scale, centerY), width: 12 * scale, height: 30 * scale),
          Radius.circular(6 * scale),
        ),
        Paint()..color = const Color(0xFF0288D1),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RobotHeadPainter oldDelegate) {
    return blinkValue != oldDelegate.blinkValue || mouthValue != oldDelegate.mouthValue ||
        antennaGlow != oldDelegate.antennaGlow || isSpeaking != oldDelegate.isSpeaking ||
        isListening != oldDelegate.isListening;
  }
}

// ========== Cat Mascot ==========
class _CatPainter extends CustomPainter {
  final double blinkValue;
  final double mouthValue;
  final double antennaGlow;
  final bool isSpeaking;
  final bool isListening;

  _CatPainter({
    required this.blinkValue,
    required this.mouthValue,
    required this.antennaGlow,
    required this.isSpeaking,
    required this.isListening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 10;
    final s = size.width / 250;

    // Shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 90 * s), width: 120 * s, height: 20 * s),
      Paint()..color = Colors.black.withOpacity(0.15),
    );

    // Body
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 30 * s), width: 100 * s, height: 90 * s),
      Paint()..color = const Color(0xFFFF8A65),
    );

    // Belly
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 40 * s), width: 60 * s, height: 50 * s),
      Paint()..color = const Color(0xFFFFE0B2),
    );

    // Tail
    final tailPath = Path()
      ..moveTo(cx + 40 * s, cy + 60 * s)
      ..quadraticBezierTo(cx + 80 * s, cy + 30 * s, cx + 70 * s, cy - 10 * s);
    canvas.drawPath(tailPath, Paint()
      ..color = const Color(0xFFFF8A65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10 * s
      ..strokeCap = StrokeCap.round);

    // Paws
    for (final dx in [-20.0, 20.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx + dx * s, cy + 75 * s), width: 22 * s, height: 14 * s),
        Paint()..color = const Color(0xFFE65100),
      );
    }

    // Head
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - 35 * s), width: 100 * s, height: 85 * s),
      Paint()..color = const Color(0xFFFF8A65),
    );

    // Ears (triangles)
    for (final side in [-1.0, 1.0]) {
      final earPath = Path()
        ..moveTo(cx + side * 35 * s, cy - 65 * s)
        ..lineTo(cx + side * 55 * s, cy - 95 * s)
        ..lineTo(cx + side * 15 * s, cy - 75 * s)
        ..close();
      canvas.drawPath(earPath, Paint()..color = const Color(0xFFFF8A65));
      // Inner ear
      final innerPath = Path()
        ..moveTo(cx + side * 37 * s, cy - 68 * s)
        ..lineTo(cx + side * 50 * s, cy - 88 * s)
        ..lineTo(cx + side * 22 * s, cy - 73 * s)
        ..close();
      canvas.drawPath(innerPath, Paint()..color = const Color(0xFFFFAB91));

      // Listening glow on ears
      if (isListening) {
        canvas.drawCircle(
          Offset(cx + side * 50 * s, cy - 88 * s), 6 * s,
          Paint()..color = Color.lerp(const Color(0xFFFF5722), const Color(0xFFFFEB3B), antennaGlow)!.withOpacity(0.6),
        );
      }
    }

    // Eyes
    final eyeY = cy - 40 * s;
    for (final side in [-1.0, 1.0]) {
      // Eye whites
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx + side * 22 * s, eyeY), width: 26 * s, height: 22 * s * blinkValue),
        Paint()..color = Colors.white,
      );
      if (blinkValue > 0.3) {
        // Cat slit pupils
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx + side * 22 * s, eyeY), width: 6 * s, height: 16 * s * blinkValue),
          Paint()..color = const Color(0xFF1B5E20),
        );
        // Eye shine
        canvas.drawCircle(Offset(cx + side * 19 * s, eyeY - 3 * s), 2.5 * s, Paint()..color = Colors.white);
      }
    }

    // Nose
    final nosePath = Path()
      ..moveTo(cx, cy - 25 * s)
      ..lineTo(cx - 5 * s, cy - 20 * s)
      ..lineTo(cx + 5 * s, cy - 20 * s)
      ..close();
    canvas.drawPath(nosePath, Paint()..color = const Color(0xFFE91E63));

    // Mouth / Whiskers
    if (isSpeaking) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy - 15 * s), width: 16 * s, height: 10 * s * mouthValue),
        Paint()..color = const Color(0xFFE91E63),
      );
    } else if (isListening) {
      canvas.drawCircle(Offset(cx, cy - 15 * s), 5 * s, Paint()..color = const Color(0xFFE91E63));
    } else {
      // Smile
      for (final side in [-1.0, 1.0]) {
        final smilePath = Path()
          ..moveTo(cx, cy - 20 * s)
          ..quadraticBezierTo(cx + side * 10 * s, cy - 10 * s, cx + side * 15 * s, cy - 18 * s);
        canvas.drawPath(smilePath, Paint()
          ..color = const Color(0xFFE91E63)..style = PaintingStyle.stroke..strokeWidth = 2 * s..strokeCap = StrokeCap.round);
      }
    }

    // Whiskers
    for (final side in [-1.0, 1.0]) {
      for (final angle in [-0.2, 0.0, 0.2]) {
        canvas.drawLine(
          Offset(cx + side * 15 * s, cy - 20 * s + angle * 10 * s),
          Offset(cx + side * 55 * s, cy - 25 * s + angle * 30 * s),
          Paint()..color = const Color(0xFF795548).withOpacity(0.5)..strokeWidth = 1.5 * s,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CatPainter old) =>
      blinkValue != old.blinkValue || mouthValue != old.mouthValue ||
      antennaGlow != old.antennaGlow || isSpeaking != old.isSpeaking || isListening != old.isListening;
}

// ========== Owl Mascot ==========
class _OwlPainter extends CustomPainter {
  final double blinkValue;
  final double mouthValue;
  final double antennaGlow;
  final bool isSpeaking;
  final bool isListening;

  _OwlPainter({
    required this.blinkValue,
    required this.mouthValue,
    required this.antennaGlow,
    required this.isSpeaking,
    required this.isListening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 10;
    final s = size.width / 250;

    // Shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 90 * s), width: 120 * s, height: 20 * s),
      Paint()..color = Colors.black.withOpacity(0.15),
    );

    // Body
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 20 * s), width: 110 * s, height: 120 * s),
      Paint()..color = const Color(0xFF8D6E63),
    );

    // Belly
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 35 * s), width: 70 * s, height: 65 * s),
      Paint()..color = const Color(0xFFD7CCC8),
    );

    // Wings
    for (final side in [-1.0, 1.0]) {
      final wingPath = Path()
        ..moveTo(cx + side * 35 * s, cy - 10 * s)
        ..quadraticBezierTo(cx + side * 75 * s, cy + 20 * s, cx + side * 45 * s, cy + 60 * s);
      canvas.drawPath(wingPath, Paint()
        ..color = const Color(0xFF6D4C41)..style = PaintingStyle.stroke
        ..strokeWidth = 14 * s..strokeCap = StrokeCap.round);
    }

    // Feet
    for (final side in [-1.0, 1.0]) {
      for (int t = -1; t <= 1; t++) {
        canvas.drawLine(
          Offset(cx + side * 15 * s, cy + 78 * s),
          Offset(cx + side * 15 * s + t * 6 * s, cy + 90 * s),
          Paint()..color = const Color(0xFFFF9800)..strokeWidth = 4 * s..strokeCap = StrokeCap.round,
        );
      }
    }

    // Head (larger, rounder)
    canvas.drawCircle(Offset(cx, cy - 35 * s), 52 * s, Paint()..color = const Color(0xFF8D6E63));

    // Ear tufts
    for (final side in [-1.0, 1.0]) {
      final tuftPath = Path()
        ..moveTo(cx + side * 30 * s, cy - 70 * s)
        ..lineTo(cx + side * 40 * s, cy - 100 * s)
        ..lineTo(cx + side * 20 * s, cy - 75 * s);
      canvas.drawPath(tuftPath, Paint()..color = const Color(0xFF6D4C41));
    }

    // Face disc
    canvas.drawCircle(Offset(cx, cy - 35 * s), 42 * s, Paint()..color = const Color(0xFFD7CCC8));

    // Big eyes
    final eyeY = cy - 40 * s;
    for (final side in [-1.0, 1.0]) {
      // Eye ring
      canvas.drawCircle(Offset(cx + side * 18 * s, eyeY), 18 * s, Paint()..color = const Color(0xFF5D4037));
      canvas.drawCircle(Offset(cx + side * 18 * s, eyeY), 16 * s, Paint()..color = Colors.white);

      if (blinkValue > 0.3) {
        // Pupil
        canvas.drawCircle(
          Offset(cx + side * 18 * s, eyeY), 9 * s * blinkValue,
          Paint()..color = const Color(0xFF1A237E),
        );
        // Shine
        canvas.drawCircle(Offset(cx + side * 15 * s, eyeY - 4 * s), 3 * s, Paint()..color = Colors.white);
      } else {
        // Closed line
        canvas.drawLine(
          Offset(cx + side * 18 * s - 10 * s, eyeY),
          Offset(cx + side * 18 * s + 10 * s, eyeY),
          Paint()..color = const Color(0xFF5D4037)..strokeWidth = 2 * s..strokeCap = StrokeCap.round,
        );
      }

      // Listening sparkle
      if (isListening) {
        canvas.drawCircle(
          Offset(cx + side * 18 * s, eyeY), 20 * s,
          Paint()..color = Color.lerp(const Color(0xFFFF5722), const Color(0xFFFFEB3B), antennaGlow)!.withOpacity(0.2),
        );
      }
    }

    // Beak
    if (isSpeaking) {
      // Open beak
      final topBeak = Path()
        ..moveTo(cx - 8 * s, cy - 22 * s)
        ..lineTo(cx, cy - 28 * s)
        ..lineTo(cx + 8 * s, cy - 22 * s)
        ..close();
      canvas.drawPath(topBeak, Paint()..color = const Color(0xFFFF9800));
      final bottomBeak = Path()
        ..moveTo(cx - 6 * s, cy - 22 * s)
        ..lineTo(cx, cy - 16 * s * (1 - mouthValue * 0.3))
        ..lineTo(cx + 6 * s, cy - 22 * s)
        ..close();
      canvas.drawPath(bottomBeak, Paint()..color = const Color(0xFFE65100));
    } else {
      final beakPath = Path()
        ..moveTo(cx - 8 * s, cy - 24 * s)
        ..lineTo(cx, cy - 16 * s)
        ..lineTo(cx + 8 * s, cy - 24 * s)
        ..close();
      canvas.drawPath(beakPath, Paint()..color = const Color(0xFFFF9800));
    }

    // Graduation cap (scholar owl)
    final capPath = Path()
      ..moveTo(cx - 35 * s, cy - 75 * s)
      ..lineTo(cx, cy - 95 * s)
      ..lineTo(cx + 35 * s, cy - 75 * s)
      ..lineTo(cx, cy - 65 * s)
      ..close();
    canvas.drawPath(capPath, Paint()..color = const Color(0xFF1A237E));
    // Tassel
    canvas.drawLine(
      Offset(cx + 35 * s, cy - 75 * s),
      Offset(cx + 45 * s, cy - 60 * s),
      Paint()..color = const Color(0xFFFFD600)..strokeWidth = 2 * s,
    );
    canvas.drawCircle(Offset(cx + 45 * s, cy - 58 * s), 3 * s, Paint()..color = const Color(0xFFFFD600));
  }

  @override
  bool shouldRepaint(covariant _OwlPainter old) =>
      blinkValue != old.blinkValue || mouthValue != old.mouthValue ||
      antennaGlow != old.antennaGlow || isSpeaking != old.isSpeaking || isListening != old.isListening;
}

// ========== Alien Mascot ==========
class _AlienPainter extends CustomPainter {
  final double blinkValue;
  final double mouthValue;
  final double antennaGlow;
  final bool isSpeaking;
  final bool isListening;

  _AlienPainter({
    required this.blinkValue,
    required this.mouthValue,
    required this.antennaGlow,
    required this.isSpeaking,
    required this.isListening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 10;
    final s = size.width / 250;

    // Shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 90 * s), width: 120 * s, height: 20 * s),
      Paint()..color = Colors.black.withOpacity(0.15),
    );

    // Body
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 30 * s), width: 80 * s, height: 90 * s),
      Paint()..color = const Color(0xFF66BB6A),
    );

    // Belly
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + 35 * s), width: 50 * s, height: 55 * s),
      Paint()..color = const Color(0xFFA5D6A7),
    );

    // Belly spots
    canvas.drawCircle(Offset(cx - 8 * s, cy + 30 * s), 4 * s, Paint()..color = const Color(0xFF43A047).withOpacity(0.5));
    canvas.drawCircle(Offset(cx + 10 * s, cy + 40 * s), 3 * s, Paint()..color = const Color(0xFF43A047).withOpacity(0.5));

    // Arms (thin tentacle-like)
    for (final side in [-1.0, 1.0]) {
      final armPath = Path()
        ..moveTo(cx + side * 40 * s, cy + 10 * s)
        ..quadraticBezierTo(cx + side * 65 * s, cy + 25 * s, cx + side * 60 * s, cy + 50 * s);
      canvas.drawPath(armPath, Paint()
        ..color = const Color(0xFF66BB6A)..style = PaintingStyle.stroke
        ..strokeWidth = 8 * s..strokeCap = StrokeCap.round);
      // 3-fingered hand
      for (int f = -1; f <= 1; f++) {
        canvas.drawLine(
          Offset(cx + side * 60 * s, cy + 50 * s),
          Offset(cx + side * 60 * s + f * 6 * s + side * 4 * s, cy + 58 * s),
          Paint()..color = const Color(0xFF66BB6A)..strokeWidth = 4 * s..strokeCap = StrokeCap.round,
        );
      }
    }

    // Legs
    for (final side in [-1.0, 1.0]) {
      canvas.drawLine(
        Offset(cx + side * 15 * s, cy + 72 * s),
        Offset(cx + side * 20 * s, cy + 88 * s),
        Paint()..color = const Color(0xFF66BB6A)..strokeWidth = 10 * s..strokeCap = StrokeCap.round,
      );
      // Feet
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx + side * 22 * s, cy + 90 * s), width: 20 * s, height: 10 * s),
        Paint()..color = const Color(0xFF43A047),
      );
    }

    // Head (large, egg-shaped)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - 40 * s), width: 110 * s, height: 90 * s),
      Paint()..color = const Color(0xFF66BB6A),
    );

    // Antennae
    for (final side in [-1.0, 1.0]) {
      canvas.drawLine(
        Offset(cx + side * 20 * s, cy - 80 * s),
        Offset(cx + side * 35 * s, cy - 105 * s),
        Paint()..color = const Color(0xFF43A047)..strokeWidth = 3 * s..strokeCap = StrokeCap.round,
      );
      final glowColor = isListening
          ? Color.lerp(const Color(0xFFFF5722), const Color(0xFFFFEB3B), antennaGlow)!
          : Color.lerp(const Color(0xFF69F0AE), const Color(0xFFB9F6CA), antennaGlow)!;
      canvas.drawCircle(
        Offset(cx + side * 35 * s, cy - 105 * s), 7 * s * (0.8 + 0.2 * antennaGlow),
        Paint()..color = glowColor.withOpacity(0.4),
      );
      canvas.drawCircle(
        Offset(cx + side * 35 * s, cy - 105 * s), 5 * s,
        Paint()..color = glowColor,
      );
    }

    // BIG eyes (alien style)
    final eyeY = cy - 42 * s;
    for (final side in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + side * 25 * s, eyeY),
          width: 34 * s, height: 28 * s * blinkValue,
        ),
        Paint()..color = Colors.black,
      );
      if (blinkValue > 0.3) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(cx + side * 25 * s, eyeY),
            width: 30 * s, height: 24 * s * blinkValue,
          ),
          Paint()..color = const Color(0xFF1B5E20),
        );
        // Pupil
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(cx + side * 25 * s, eyeY),
            width: 14 * s, height: 14 * s * blinkValue,
          ),
          Paint()..color = Colors.black,
        );
        // Big shine
        canvas.drawCircle(Offset(cx + side * 20 * s, eyeY - 5 * s), 5 * s, Paint()..color = Colors.white.withOpacity(0.8));
        canvas.drawCircle(Offset(cx + side * 30 * s, eyeY + 3 * s), 2.5 * s, Paint()..color = Colors.white.withOpacity(0.5));
      }
    }

    // Mouth
    if (isSpeaking) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy - 18 * s), width: 20 * s, height: 12 * s * mouthValue),
        Paint()..color = const Color(0xFF1B5E20),
      );
    } else if (isListening) {
      canvas.drawCircle(Offset(cx, cy - 18 * s), 5 * s, Paint()..color = const Color(0xFF1B5E20));
    } else {
      final smilePath = Path()
        ..moveTo(cx - 12 * s, cy - 18 * s)
        ..quadraticBezierTo(cx, cy - 10 * s, cx + 12 * s, cy - 18 * s);
      canvas.drawPath(smilePath, Paint()
        ..color = const Color(0xFF1B5E20)..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * s..strokeCap = StrokeCap.round);
    }

    // Cheek spots
    for (final side in [-1.0, 1.0]) {
      canvas.drawCircle(
        Offset(cx + side * 40 * s, cy - 28 * s), 6 * s,
        Paint()..color = const Color(0xFF69F0AE).withOpacity(0.4),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AlienPainter old) =>
      blinkValue != old.blinkValue || mouthValue != old.mouthValue ||
      antennaGlow != old.antennaGlow || isSpeaking != old.isSpeaking || isListening != old.isListening;
}
