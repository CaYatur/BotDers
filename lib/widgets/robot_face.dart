import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/face_config.dart';

/// Tableti robotun yüzü yapan tam ekran, ayarlanabilir, canlı yüz.
/// Göz kırpar, etrafa bakar, nefes alır, duyguya göre ifade değiştirir,
/// konuşurken ağzı sesin şiddetine göre açılıp kapanır.
class RobotFace extends StatefulWidget {
  final FaceConfig config;
  final Emotion emotion;

  /// Konuşma sesinin anlık şiddeti (0..1). Her karede okunur.
  final double Function()? mouthLevel;

  /// Mikrofonun anlık seviyesi (0..1). Dinlerken gösterge için.
  final double Function()? micLevel;
  final bool listening;

  const RobotFace({
    super.key,
    required this.config,
    this.emotion = Emotion.neutral,
    this.mouthLevel,
    this.micLevel,
    this.listening = false,
  });

  @override
  State<RobotFace> createState() => _RobotFaceState();
}

class FaceAnim extends ChangeNotifier {
  double t = 0; // saniye
  FacePose pose = const FacePose();
  double blink = 1; // 1 açık, 0 kapalı
  double gazeX = 0, gazeY = 0;
  double mouth = 0;
  double mic = 0;
  void tick() => notifyListeners();
}

class _RobotFaceState extends State<RobotFace> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _anim = FaceAnim();
  final _rnd = math.Random();
  Duration _last = Duration.zero;

  double _nextBlink = 2;
  double _blinkStart = -10;
  bool _doubleBlink = false;
  double _nextGaze = 1;
  double _targetGX = 0, _targetGY = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    final dtRaw = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final dt = dtRaw.clamp(0.0, 0.1);
    final cfg = widget.config;
    final speed = cfg.animSpeed;
    final a = _anim;
    a.t += dt * speed;

    // Duyguya yumuşak geçiş
    final target = FacePose.forEmotion(widget.emotion);
    final k = 1 - math.exp(-dt * 7);
    a.pose = FacePose.lerp(a.pose, target, k);

    // Göz kırpma
    final sleeping = widget.emotion == Emotion.sleeping;
    if (!sleeping && a.t >= _nextBlink) {
      _blinkStart = a.t;
      _doubleBlink = _rnd.nextDouble() < 0.18;
      final minS = cfg.blinkMinSec, maxS = math.max(cfg.blinkMinSec, cfg.blinkMaxSec);
      _nextBlink = a.t + minS + _rnd.nextDouble() * (maxS - minS) + (_doubleBlink ? 0.35 : 0);
    }
    double blinkAt(double start) {
      final p = (a.t - start) / 0.16;
      if (p < 0 || p > 1) return 1;
      return 1 - math.sin(p * math.pi);
    }

    a.blink = math.min(blinkAt(_blinkStart), _doubleBlink ? blinkAt(_blinkStart + 0.22) : 1.0);

    // Etrafa bakma
    if (cfg.lookAround && !widget.listening && !sleeping && a.t >= _nextGaze) {
      final center = _rnd.nextDouble() < 0.45;
      _targetGX = center ? 0 : (_rnd.nextDouble() * 2 - 1) * 0.9;
      _targetGY = center ? 0 : (_rnd.nextDouble() * 2 - 1) * 0.5;
      _nextGaze = a.t + 1.2 + _rnd.nextDouble() * 3;
    }
    if (widget.listening || !cfg.lookAround) {
      _targetGX = 0;
      _targetGY = 0;
    }
    final gk = 1 - math.exp(-dt * 9);
    a.gazeX += (_targetGX + a.pose.gazeX - a.gazeX) * gk;
    a.gazeY += (_targetGY + a.pose.gazeY - a.gazeY) * gk;

    // Ağız: konuşma şiddetini yumuşat
    final level = (widget.mouthLevel?.call() ?? 0).clamp(0.0, 1.0);
    final mk = 1 - math.exp(-dt * (level > a.mouth ? 28 : 14));
    a.mouth += (level - a.mouth) * mk;
    final mic = (widget.micLevel?.call() ?? 0).clamp(0.0, 1.0);
    a.mic += (mic - a.mic) * (1 - math.exp(-dt * 12));

    a.tick();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: RobotFacePainter(
          anim: _anim,
          config: widget.config,
          emotion: widget.emotion,
          listening: widget.listening,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class RobotFacePainter extends CustomPainter {
  final FaceAnim anim;
  final FaceConfig config;
  final Emotion emotion;
  final bool listening;

  RobotFacePainter({
    required this.anim,
    required this.config,
    required this.emotion,
    required this.listening,
  }) : super(repaint: anim);

  @override
  void paint(Canvas canvas, Size size) {
    final c = config;
    final w = size.width, h = size.height;
    if (w <= 0 || h <= 0) return;
    final pose = anim.pose;
    final t = anim.t;

    // Arka plan
    final bgRect = Offset.zero & size;
    canvas.drawRect(
      bgRect,
      Paint()
        ..shader = ui.Gradient.linear(Offset(w / 2, 0), Offset(w / 2, h), [c.bgTop, c.bgBottom]),
    );
    canvas.drawRect(
      bgRect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w / 2, h * 0.45),
          math.max(w, h) * 0.75,
          [Colors.white.withValues(alpha: 0.06), Colors.black.withValues(alpha: 0.25)],
        ),
    );

    // Yüz ölçüsü: yatay tablette yüksekliğe göre, dikeyde genişliğe göre sınırla
    final unit = math.min(w, h * 1.7);
    final fx = (w - unit) / 2; // yüzü ortala
    double X(double r) => fx + r * unit;

    final breathe = c.breathe ? math.sin(t * 1.7) * 0.012 : 0.0;
    final bob = c.breathe ? math.sin(t * 1.7) * h * 0.006 : 0.0;

    // Gözler
    final eyeW = c.eyeWidth * unit * pose.scale * (1 + breathe);
    final eyeH = c.eyeHeight * h * pose.scale * (1 + breathe);
    final eyeCy = c.eyeY * h + bob;
    final gx = anim.gazeX * eyeW * 0.35;
    final gy = anim.gazeY * eyeH * 0.12;
    final leftC = Offset(X(0.5 - c.eyeSpacing / 2) + gx, eyeCy + gy);
    final rightC = Offset(X(0.5 + c.eyeSpacing / 2) + gx, eyeCy + gy);

    final open = (pose.openness * anim.blink).clamp(0.0, 1.0);
    final heartEyes = emotion == Emotion.love;
    final eyeColor = heartEyes ? const Color(0xFFFF5C8A) : c.eyeColor;

    for (final side in [-1, 1]) {
      final center = side < 0 ? leftC : rightC;
      double eyeOpen = open;
      double smile = pose.smileEyes;
      if (emotion == Emotion.wink && side > 0) {
        eyeOpen = 0;
        smile = 1;
      }
      final spec = _EyeSpec(
        center: center,
        width: eyeW,
        height: eyeH,
        open: eyeOpen,
        smile: smile,
        tilt: pose.tilt,
        side: side.toDouble(),
        color: eyeColor,
        heart: heartEyes,
        pulse: heartEyes ? 1 + math.sin(t * 6) * 0.06 : 1,
      );
      if (c.glow && c.glowStrength > 0) {
        final sigma = 6 + c.glowStrength * eyeW * 0.25;
        final glowPaint = Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.decal)
          ..color = Colors.white.withValues(alpha: (0.35 + c.glowStrength * 0.55).clamp(0.0, 1.0));
        _drawEye(canvas, spec, size, glowPaint);
      }
      _drawEye(canvas, spec, size, null);
    }

    // Kaşlar
    if (c.brows) {
      final bp = Paint()
        ..color = c.browColor
        ..strokeWidth = math.max(2, c.browThickness * h)
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (final side in [-1, 1]) {
        final center = side < 0 ? leftC : rightC;
        final top = center.dy - eyeH / 2 - h * 0.05 - pose.browRaise * h * 0.035;
        final inner = top + pose.tilt * h * 0.03;
        final outer = top - pose.tilt * h * 0.015;
        final xi = center.dx - side * eyeW * 0.55;
        final xo = center.dx + side * eyeW * 0.65;
        final path = Path()
          ..moveTo(xi, inner)
          ..quadraticBezierTo((xi + xo) / 2, math.min(inner, outer) - h * 0.012, xo, outer);
        canvas.drawPath(path, bp);
      }
    }

    // Yanaklar
    if (c.cheeks) {
      final cp = Paint()
        ..color = c.cheekColor
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * 0.02);
      final amt = (0.55 + pose.smileEyes * 0.45 + (heartEyes ? 0.3 : 0)).clamp(0.0, 1.0);
      cp.color = c.cheekColor.withValues(alpha: c.cheekColor.a * amt);
      for (final center in [leftC, rightC]) {
        final dir = center == leftC ? -1 : 1;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(center.dx + dir * eyeW * 0.55, eyeCy + eyeH * 0.62 + h * 0.03),
            width: unit * 0.09,
            height: h * 0.06,
          ),
          cp,
        );
      }
    }

    // Ağız
    final speech = anim.mouth;
    final mouthOpen = math.max(pose.mouthOpen * (emotion == Emotion.laughing ? (0.6 + 0.4 * math.sin(t * 14).abs()) : 1), speech);
    _drawMouth(canvas, size, unit, fx, mouthOpen, speech, pose.mouthCurve, bob);

    // Süslemeler
    _drawExtras(canvas, size, unit, leftC, rightC, eyeW, eyeH);

    // Dinleme göstergesi
    if (listening) _drawListening(canvas, size, unit);

    if (c.scanlines) {
      final sp = Paint()..color = Colors.black.withValues(alpha: 0.13);
      for (double y = 0; y < h; y += 4) {
        canvas.drawRect(Rect.fromLTWH(0, y, w, 1.5), sp);
      }
    }
  }

  // ---------------- Göz ----------------

  void _drawEye(Canvas canvas, _EyeSpec e, Size size, Paint? layerPaint) {
    final c = config;
    final bounds = Rect.fromCenter(center: e.center, width: e.width * 3, height: e.height * 3);
    canvas.saveLayer(bounds, layerPaint ?? Paint());

    final fill = Paint()..color = e.color;
    const closedThreshold = 0.12;

    if (e.heart) {
      _drawHeart(canvas, e.center, e.width * 1.25 * e.pulse, fill);
      canvas.restore();
      return;
    }

    if (e.open <= closedThreshold) {
      // Kapalı göz: kavisli çizgi (uyurken aşağı, gülerken yukarı)
      final stroke = Paint()
        ..color = e.color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(3, e.width * 0.16);
      final up = e.smile > 0.5 ? -1.0 : 1.0;
      final path = Path()
        ..moveTo(e.center.dx - e.width * 0.55, e.center.dy)
        ..quadraticBezierTo(e.center.dx, e.center.dy + up * e.width * 0.35, e.center.dx + e.width * 0.55, e.center.dy);
      canvas.drawPath(path, stroke);
      canvas.restore();
      return;
    }

    final eh = math.max(e.height * e.open, e.width * 0.2);
    final rect = Rect.fromCenter(center: e.center, width: e.width, height: eh);
    canvas.drawPath(_eyePath(c.eyeShape, rect), fill);

    final cut = Paint()..blendMode = BlendMode.dstOut;

    // Gülen göz: alttan kavisli kes ("^ ^")
    if (e.smile > 0.02) {
      final depth = e.smile * eh * 0.75;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(e.center.dx, rect.bottom + eh * 0.35 - depth * 0.6 + eh * 0.25),
          width: e.width * 1.6,
          height: eh * 0.9 + depth,
        ).translate(0, eh * 0.1 * (1 - e.smile)),
        cut,
      );
    }

    // Üzgün / kızgın: üst köşeyi eğimli kes
    if (e.tilt.abs() > 0.02) {
      final d = e.tilt.abs() * eh * 0.45;
      // üzgünde dış üst köşe, kızgında iç üst köşe kesilir
      final cutOuter = e.tilt < 0;
      final outerX = e.center.dx + e.side * e.width * 0.6;
      final innerX = e.center.dx - e.side * e.width * 0.6;
      final hiX = cutOuter ? outerX : innerX;
      final loX = cutOuter ? innerX : outerX;
      final path = Path()
        ..moveTo(hiX, rect.top + d)
        ..lineTo(loX, rect.top - 1)
        ..lineTo(loX, rect.top - eh)
        ..lineTo(hiX, rect.top - eh)
        ..close();
      canvas.drawPath(path, cut);
    }

    // Göz bebeği
    if (c.pupils) {
      final ps = math.min(e.width, eh) * c.pupilSize;
      final pc = Offset(
        e.center.dx + anim.gazeX * e.width * 0.18,
        e.center.dy + anim.gazeY * eh * 0.15,
      );
      canvas.drawCircle(pc, ps / 2, Paint()..color = c.pupilColor);
    }

    // Parıltı
    if (c.highlights && layerPaint == null) {
      final hp = Paint()..color = Colors.white.withValues(alpha: 0.85);
      final r = math.min(e.width, eh) * 0.16;
      canvas.drawCircle(Offset(e.center.dx - e.width * 0.18, e.center.dy - eh * 0.22), r, hp);
      canvas.drawCircle(
          Offset(e.center.dx + e.width * 0.12, e.center.dy - eh * 0.05), r * 0.45, hp..color = Colors.white.withValues(alpha: 0.6));
    }
    canvas.restore();
  }

  Path _eyePath(String shape, Rect r) {
    switch (shape) {
      case 'circle':
        final d = math.min(r.width, r.height);
        return Path()..addOval(Rect.fromCenter(center: r.center, width: r.width, height: math.min(r.height, math.max(d, r.width))));
      case 'oval':
        return Path()..addOval(r);
      case 'rounded':
        return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(math.min(r.width, r.height) * 0.28)));
      case 'square':
        return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(math.min(r.width, r.height) * 0.08)));
      case 'diamond':
        return Path()
          ..moveTo(r.center.dx, r.top)
          ..lineTo(r.right, r.center.dy)
          ..lineTo(r.center.dx, r.bottom)
          ..lineTo(r.left, r.center.dy)
          ..close();
      case 'pill':
      default:
        return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(math.min(r.width, r.height) / 2)));
    }
  }

  void _drawHeart(Canvas canvas, Offset c, double s, Paint p) {
    final path = Path()
      ..moveTo(c.dx, c.dy + s * 0.38)
      ..cubicTo(c.dx - s * 0.62, c.dy - s * 0.05, c.dx - s * 0.32, c.dy - s * 0.55, c.dx, c.dy - s * 0.22)
      ..cubicTo(c.dx + s * 0.32, c.dy - s * 0.55, c.dx + s * 0.62, c.dy - s * 0.05, c.dx, c.dy + s * 0.38)
      ..close();
    canvas.drawPath(path, p);
  }

  // ---------------- Ağız ----------------

  void _drawMouth(Canvas canvas, Size size, double unit, double fx, double open, double speech, double curve, double bob) {
    final c = config;
    if (c.mouthStyle == 'none') return;
    final w = size.width, h = size.height;
    final mw = c.mouthWidth * unit;
    final cx = w / 2;
    final cy = c.mouthY * h + bob;
    final th = math.max(3.0, c.mouthThickness * h);
    final left = cx - mw / 2, right = cx + mw / 2;

    final stroke = Paint()
      ..color = c.mouthColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = th
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final inner = Paint()..color = Color.lerp(c.bgBottom, Colors.black, 0.55)!;

    switch (c.mouthStyle) {
      case 'line':
        if (open < 0.08) {
          canvas.drawLine(Offset(left, cy), Offset(right, cy), stroke);
        } else {
          final r = RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy), width: mw, height: th + open * mw * 0.35),
            Radius.circular(th),
          );
          canvas.drawRRect(r, inner);
          canvas.drawRRect(r, stroke);
        }
        break;

      case 'open':
        final ow = mw * (0.35 + open * 0.25);
        final oh = mw * (0.12 + open * 0.38);
        final r = Rect.fromCenter(center: Offset(cx, cy), width: ow, height: oh);
        canvas.drawOval(r, inner);
        canvas.drawOval(r, stroke);
        break;

      case 'bars':
        const n = 9;
        final gap = mw / n;
        final bw = gap * 0.55;
        final barPaint = Paint()..color = c.mouthColor;
        for (int i = 0; i < n; i++) {
          final x = left + gap * (i + 0.5);
          final rel = (i - (n - 1) / 2) / ((n - 1) / 2); // -1..1
          final shape = 1 - rel * rel; // ortası yüksek
          final wobble = 0.55 + 0.45 * math.sin(anim.t * 11 + i * 1.7).abs();
          final base = th * 0.9;
          final speak = speech * mw * 0.32 * (0.35 + shape * 0.65) * wobble;
          final idleCurve = -curve * rel * rel * mw * 0.08; // gülümseme kavisi
          final bh = base + speak + (open - speech).clamp(0.0, 1.0) * mw * 0.2 * shape;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, cy + idleCurve), width: bw, height: bh),
              Radius.circular(bw / 2),
            ),
            barPaint,
          );
        }
        break;

      case 'wave':
        final path = Path();
        final amp = th * 0.4 + open * mw * 0.12;
        for (int i = 0; i <= 60; i++) {
          final p = i / 60;
          final x = left + p * mw;
          final env = math.sin(p * math.pi);
          final smileY = -curve * (1 - math.pow(2 * p - 1, 2)) * mw * 0.12 * -1;
          final y = cy + smileY + math.sin(p * math.pi * 6 + anim.t * 9) * amp * env;
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        canvas.drawPath(path, stroke);
        break;

      case 'cat':
        final s = mw * 0.5;
        final path = Path()
          ..moveTo(cx - s, cy - s * 0.12)
          ..quadraticBezierTo(cx - s * 0.5, cy + s * 0.45 * (0.4 + curve.abs() * 0.6), cx, cy)
          ..quadraticBezierTo(cx + s * 0.5, cy + s * 0.45 * (0.4 + curve.abs() * 0.6), cx + s, cy - s * 0.12);
        if (open > 0.08) {
          final r = Rect.fromCenter(center: Offset(cx, cy + s * 0.32 + open * s * 0.2), width: s * 0.7, height: s * 0.25 + open * s * 0.6);
          canvas.drawOval(r, inner);
          canvas.drawOval(r, stroke..strokeWidth = th * 0.8);
          stroke.strokeWidth = th;
        }
        canvas.drawPath(path, stroke);
        break;

      case 'smile':
      default:
        final bend = curve * mw * 0.28;
        if (open < 0.08) {
          final path = Path()
            ..moveTo(left, cy - bend * 0.25)
            ..quadraticBezierTo(cx, cy + bend, right, cy - bend * 0.25);
          canvas.drawPath(path, stroke);
        } else {
          final topBend = bend * 0.35;
          final depth = open * mw * 0.42;
          final l = left + mw * 0.06 * open, r = right - mw * 0.06 * open;
          final path = Path()
            ..moveTo(l, cy - bend * 0.25)
            ..quadraticBezierTo(cx, cy + topBend, r, cy - bend * 0.25)
            ..quadraticBezierTo(cx, cy + math.max(topBend + 4, bend) + depth * 1.6, l, cy - bend * 0.25)
            ..close();
          canvas.drawPath(path, inner);
          // Dil
          canvas.save();
          canvas.clipPath(path);
          canvas.drawOval(
            Rect.fromCenter(center: Offset(cx, cy + math.max(topBend, bend) + depth * 0.9), width: mw * 0.45, height: depth * 0.9),
            Paint()..color = const Color(0xFFFF6F91).withValues(alpha: 0.85),
          );
          canvas.restore();
          canvas.drawPath(path, stroke);
        }
        break;
    }
  }

  // ---------------- Süslemeler ----------------

  void _drawExtras(Canvas canvas, Size size, double unit, Offset lc, Offset rc, double eyeW, double eyeH) {
    final t = anim.t;
    final w = size.width, h = size.height;
    switch (emotion) {
      case Emotion.sleeping:
        for (int i = 0; i < 3; i++) {
          final p = ((t * 0.35) + i / 3) % 1.0;
          final x = rc.dx + eyeW * 0.8 + p * unit * 0.12;
          final y = rc.dy - eyeH * 0.4 - p * h * 0.3;
          _text(canvas, 'Z', Offset(x, y), unit * (0.035 + p * 0.04),
              config.eyeColor.withValues(alpha: (1 - p) * 0.9));
        }
        break;
      case Emotion.music:
        for (int i = 0; i < 4; i++) {
          final p = ((t * 0.3) + i / 4) % 1.0;
          final leftSide = i.isEven;
          final x = (leftSide ? lc.dx - eyeW * 1.4 : rc.dx + eyeW * 1.4) + math.sin(t * 2 + i) * unit * 0.02;
          final y = h * 0.85 - p * h * 0.75;
          _text(canvas, i % 3 == 0 ? '♫' : '♪', Offset(x, y), unit * 0.05,
              config.eyeColor.withValues(alpha: math.sin(p * math.pi) * 0.9));
        }
        break;
      case Emotion.love:
        final hp = Paint();
        for (int i = 0; i < 5; i++) {
          final p = ((t * 0.25) + i / 5) % 1.0;
          final x = w * (0.12 + (i * 0.19) % 0.8) + math.sin(t * 1.5 + i) * unit * 0.015;
          final y = h * 0.95 - p * h * 0.9;
          hp.color = const Color(0xFFFF5C8A).withValues(alpha: math.sin(p * math.pi) * 0.7);
          _drawHeart(canvas, Offset(x, y), unit * 0.045, hp);
        }
        break;
      case Emotion.thinking:
        for (int i = 0; i < 3; i++) {
          final a = 0.3 + 0.7 * ((math.sin(t * 5 - i * 0.9) + 1) / 2);
          canvas.drawCircle(
            Offset(rc.dx + eyeW * (0.9 + i * 0.45), rc.dy - eyeH * 0.75 - i * h * 0.02),
            unit * (0.009 + i * 0.004),
            Paint()..color = config.eyeColor.withValues(alpha: a),
          );
        }
        break;
      case Emotion.surprised:
        _text(canvas, '!', Offset(rc.dx + eyeW * 1.1, rc.dy - eyeH * 0.6), unit * 0.07,
            config.eyeColor.withValues(alpha: 0.5 + 0.5 * math.sin(t * 8).abs()));
        break;
      case Emotion.confused:
        _text(canvas, '?', Offset(rc.dx + eyeW * 1.1, rc.dy - eyeH * 0.6), unit * 0.07,
            config.eyeColor.withValues(alpha: 0.8));
        break;
      default:
        break;
    }
  }

  void _drawListening(Canvas canvas, Size size, double unit) {
    final w = size.width, h = size.height;
    final cy = h * 0.94;
    final level = anim.mic;
    final p = Paint()..color = config.eyeColor.withValues(alpha: 0.85);
    const n = 5;
    for (int i = 0; i < n; i++) {
      final rel = (i - 2).abs();
      final bh = unit * 0.008 + level * unit * 0.05 * (1 - rel * 0.25) * (0.6 + 0.4 * math.sin(anim.t * 12 + i));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w / 2 + (i - 2) * unit * 0.018, cy), width: unit * 0.009, height: bh),
          Radius.circular(unit * 0.005),
        ),
        p,
      );
    }
    final pulse = (anim.t * 1.2) % 1.0;
    canvas.drawCircle(
      Offset(w / 2, cy),
      unit * (0.05 + pulse * 0.03),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = config.eyeColor.withValues(alpha: (1 - pulse) * 0.5),
    );
  }

  void _text(Canvas canvas, String s, Offset at, double fontSize, Color color) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: fontSize, color: color, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant RobotFacePainter oldDelegate) =>
      oldDelegate.config != config || oldDelegate.emotion != emotion || oldDelegate.listening != listening;
}

class _EyeSpec {
  final Offset center;
  final double width, height, open, smile, tilt, side, pulse;
  final Color color;
  final bool heart;
  _EyeSpec({
    required this.center,
    required this.width,
    required this.height,
    required this.open,
    required this.smile,
    required this.tilt,
    required this.side,
    required this.color,
    required this.heart,
    required this.pulse,
  });
}
