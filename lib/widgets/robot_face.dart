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

  /// Özel gün / doğum günü: parti şapkası ve konfeti.
  final bool party;

  /// Gözlerin bakacağı nokta (-1..1). null ise robot kendi kendine etrafa bakar.
  final Offset? Function()? gazeTarget;

  /// Ekranın altında altyazı vb. için yüze girilmeyecek alan (piksel).
  final double bottomReserve;

  /// Ekranın üstünde saat vb. için yüze girilmeyecek alan (piksel).
  final double topReserve;

  const RobotFace({
    super.key,
    required this.config,
    this.emotion = Emotion.neutral,
    this.mouthLevel,
    this.micLevel,
    this.listening = false,
    this.party = false,
    this.gazeTarget,
    this.bottomReserve = 0,
    this.topReserve = 0,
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
  Color? eyeColor;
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
    final strength = cfg.expressionStrength;
    final rawTarget = FacePose.forEmotion(widget.emotion);
    final target = strength == 1.0 ? rawTarget : FacePose.lerp(const FacePose(), rawTarget, strength).clamped();
    final k = 1 - math.exp(-dt * 7);
    a.pose = FacePose.lerp(a.pose, target, k);

    // Duyguya göre göz rengi
    final wantColor = cfg.emotionColors ? (cfg.emotionEyeColors[widget.emotion.name] ?? cfg.eyeColor) : cfg.eyeColor;
    a.eyeColor = a.eyeColor == null ? wantColor : Color.lerp(a.eyeColor, wantColor, 1 - math.exp(-dt * 5));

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
    final look = sleeping ? null : widget.gazeTarget?.call();
    if (look != null) {
      _targetGX = look.dx.clamp(-1.0, 1.0);
      _targetGY = look.dy.clamp(-1.0, 1.0) * 0.7;
      _nextGaze = a.t + 1.5;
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
          party: widget.party,
          bottomReserve: widget.bottomReserve,
          topReserve: widget.topReserve,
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
  final bool party;
  final double bottomReserve;
  final double topReserve;

  RobotFacePainter({
    required this.anim,
    required this.config,
    required this.emotion,
    required this.listening,
    this.party = false,
    this.bottomReserve = 0,
    this.topReserve = 0,
  }) : super(repaint: anim);

  Color get _eye => anim.eyeColor ?? config.eyeColor;
  Color _tint(Color part) => config.emotionColors && part == config.eyeColor ? _eye : part;

  @override
  void paint(Canvas canvas, Size size) {
    final c = config;
    final w = size.width, h = size.height;
    if (w <= 0 || h <= 0) return;
    final pose = anim.pose;
    final t = anim.t;

    // Arka plan
    if (c.flip) {
      canvas.save();
      canvas.translate(w, h);
      canvas.rotate(math.pi);
    }
    _drawBackground(canvas, size, t);
    _drawParticles(canvas, size, t, c.particles, c.particleColor, c.particleAmount, c.particleSpeed);
    if (party && c.specialDayParty && c.particles != 'confetti') {
      _drawParticles(canvas, size, t, 'confetti', Colors.white, 0.45, 1);
    }

    // Yerleşim: yüz, ekranın güvenli alanındaki bir kutuya çizilir; böylece hiçbir ekranda
    // taşmaz, dinleme göstergesine ve altyazıya girmez.
    final layout = FaceLayout.compute(size, c, bottomReserve: bottomReserve, topReserve: topReserve);
    final box = layout.face;
    canvas.save();
    canvas.translate(box.left, box.top);
    final fsize = box.size;
    {
    final w = fsize.width, h = fsize.height;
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
    final eyeColor = heartEyes ? const Color(0xFFFF5C8A) : _eye;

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
        _drawEye(canvas, spec, fsize, glowPaint);
      }
      _drawEye(canvas, spec, fsize, null);
    }

    // Kaşlar
    if (c.brows) {
      final bp = Paint()
        ..color = _tint(c.browColor)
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
    final talk = speech * c.mouthTalk;
    final mouthOpen = math.max(
        math.max(pose.mouthOpen * (emotion == Emotion.laughing ? (0.6 + 0.4 * math.sin(t * 14).abs()) : 1), talk),
        c.mouthRestOpen);
    _drawMouth(canvas, fsize, unit, fx, mouthOpen.clamp(0.0, 1.0), talk.clamp(0.0, 1.0), pose.mouthCurve * c.mouthSmile, bob);

    // Süslemeler
    _drawExtras(canvas, fsize, unit, leftC, rightC, eyeW, eyeH);

    // Aksesuar
    final acc = party && c.specialDayParty ? 'partyHat' : c.accessory;
    if (acc != 'none') _drawAccessory(canvas, acc, leftC, rightC, eyeW, eyeH, unit, h);

    }
    canvas.restore(); // yerleşim

    // Dinleme göstergesi (yüzün altındaki kendi şeridinde)
    if (listening) _drawListening(canvas, layout.indicator);

    if (c.scanlines) {
      final sp = Paint()..color = Colors.black.withValues(alpha: 0.13);
      for (double y = 0; y < h; y += 4) {
        canvas.drawRect(Rect.fromLTWH(0, y, w, 1.5), sp);
      }
    }

    if (c.frame) {
      final short = math.min(w, h);
      final fw = c.frameWidth * short;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(fw / 2, fw / 2, w - fw, h - fw),
        Radius.circular(c.frameRadius * short),
      );
      // çerçevenin dışını da doldur (köşeler)
      final outer = Path()..addRect(Offset.zero & size);
      final inner = Path()..addRRect(r.deflate(fw / 2));
      canvas.drawPath(Path.combine(PathOperation.difference, outer, inner), Paint()..color = c.frameColor);
      canvas.drawRRect(
        r.deflate(fw / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, fw * 0.15)
          ..color = Colors.black.withValues(alpha: 0.25),
      );
    }
    if (c.flip) canvas.restore();
  }

  // ---------------- Arka plan ----------------

  void _drawBackground(Canvas canvas, Size size, double t) {
    final c = config;
    final w = size.width, h = size.height;
    final bgRect = Offset.zero & size;
    final partyNow = c.bgStyle == 'party' || (c.musicParty && emotion == Emotion.music);
    switch (c.bgStyle) {
      case 'image':
        // Resim, yüzün arkasındaki ayrı katmanda çizilir; burada yalnızca karartma.
        if (c.bgImageDim > 0) canvas.drawRect(bgRect, Paint()..color = Colors.black.withValues(alpha: c.bgImageDim));
        break;
      case 'solid':
        canvas.drawRect(bgRect, Paint()..color = c.bgBottom);
        break;
      case 'radial':
        canvas.drawRect(
          bgRect,
          Paint()..shader = ui.Gradient.radial(Offset(w / 2, h * 0.45), math.max(w, h) * 0.7, [c.bgTop, c.bgBottom]),
        );
        break;
      default:
        canvas.drawRect(
          bgRect,
          Paint()..shader = ui.Gradient.linear(Offset(w / 2, 0), Offset(w / 2, h), [c.bgTop, c.bgBottom]),
        );
    }
    if (partyNow) {
      // Yavaşça dönen renkli ışık lekeleri
      for (int i = 0; i < 4; i++) {
        final hue = (t * 40 + i * 90) % 360;
        final col = HSVColor.fromAHSV(1, hue, 0.8, 1).toColor();
        final ang = t * 0.4 + i * math.pi / 2;
        final center = Offset(w / 2 + math.cos(ang) * w * 0.35, h / 2 + math.sin(ang * 1.3) * h * 0.35);
        canvas.drawCircle(
          center,
          math.max(w, h) * 0.45,
          Paint()
            ..shader = ui.Gradient.radial(center, math.max(w, h) * 0.45, [col.withValues(alpha: 0.35), col.withValues(alpha: 0)]),
        );
      }
    }
    if (c.vignette) {
      canvas.drawRect(
        bgRect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(w / 2, h * 0.45),
            math.max(w, h) * 0.75,
            [Colors.white.withValues(alpha: 0.06), Colors.black.withValues(alpha: 0.25)],
          ),
      );
    }
  }

  static double _hash(int i, int salt) {
    final x = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453;
    return x - x.floorToDouble();
  }

  void _drawParticles(Canvas canvas, Size size, double t, String kind, Color color, double amount, double speed) {
    if (kind == 'none' || amount <= 0) return;
    final w = size.width, h = size.height;
    final unit = math.min(w, h);
    final n = (8 + amount * 60).round();
    final p = Paint();
    const confettiColors = [
      Color(0xFFFF5C8A),
      Color(0xFFFFD166),
      Color(0xFF06D6A0),
      Color(0xFF4CC9F0),
      Color(0xFFB388FF),
      Color(0xFFFF9F1C),
    ];
    for (int i = 0; i < n; i++) {
      final rx = _hash(i, 1), ry = _hash(i, 2), rs = _hash(i, 3), rp = _hash(i, 4);
      final sz = unit * (0.006 + rs * 0.014);
      switch (kind) {
        case 'stars':
        case 'sparkles':
          final tw = 0.5 + 0.5 * math.sin(t * speed * (1.5 + rs * 3) + rp * 6.28);
          final pos = Offset(rx * w, ry * h);
          p.color = color.withValues(alpha: color.a * (kind == 'stars' ? 0.25 + 0.65 * tw : tw));
          if (kind == 'stars') {
            canvas.drawCircle(pos, sz * 0.35, p);
          } else {
            _drawSparkle(canvas, pos, sz * 1.4 * (0.5 + tw * 0.5), p);
          }
          break;
        case 'bubbles':
          final y = h + sz * 4 - ((t * speed * (0.04 + rs * 0.06) + ry) % 1.0) * (h + sz * 8);
          final x = rx * w + math.sin(t * speed + rp * 6) * unit * 0.02;
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1, sz * 0.15)
            ..color = color.withValues(alpha: color.a * 0.5);
          canvas.drawCircle(Offset(x, y), sz * 1.6, p);
          p.style = PaintingStyle.fill;
          break;
        case 'snow':
          final y = -sz * 4 + ((t * speed * (0.05 + rs * 0.06) + ry) % 1.0) * (h + sz * 8);
          final x = rx * w + math.sin(t * speed * 0.8 + rp * 6) * unit * 0.03;
          p.color = color.withValues(alpha: color.a * (0.5 + rs * 0.4));
          canvas.drawCircle(Offset(x, y), sz * 0.6, p);
          break;
        case 'hearts':
          final y = h + sz * 4 - ((t * speed * (0.04 + rs * 0.05) + ry) % 1.0) * (h + sz * 8);
          final x = rx * w + math.sin(t * speed + rp * 6) * unit * 0.02;
          p.color = color.withValues(alpha: color.a * 0.55);
          _drawHeart(canvas, Offset(x, y), sz * 2.2, p);
          break;
        case 'confetti':
          final y = -sz * 4 + ((t * speed * (0.06 + rs * 0.08) + ry) % 1.0) * (h + sz * 8);
          final x = rx * w + math.sin(t * speed * 1.3 + rp * 6) * unit * 0.025;
          p.color = confettiColors[i % confettiColors.length].withValues(alpha: 0.85);
          canvas.save();
          canvas.translate(x, y);
          canvas.rotate(t * speed * (1 + rs * 3) + rp * 6);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: sz * 1.4, height: sz * 0.6), p);
          canvas.restore();
          break;
      }
    }
  }

  void _drawSparkle(Canvas canvas, Offset c, double s, Paint p) {
    final path = Path()
      ..moveTo(c.dx, c.dy - s)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + s, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + s)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - s, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - s)
      ..close();
    canvas.drawPath(path, p);
  }

  // ---------------- Aksesuar ----------------

  void _drawAccessory(Canvas canvas, String kind, Offset lc, Offset rc, double eyeW, double eyeH, double unit, double h) {
    final col = kind == 'partyHat' && config.accessory != 'partyHat' ? const Color(0xFFFF5C8A) : config.accessoryColor;
    final fill = Paint()..color = col;
    final dark = Paint()..color = Color.lerp(col, Colors.black, 0.35)!;
    final cx = (lc.dx + rc.dx) / 2;
    final top = math.min(lc.dy, rc.dy) - eyeH / 2; // gözlerin üstü
    final span = (rc.dx - lc.dx) + eyeW;
    final t = anim.t;
    switch (kind) {
      case 'antenna':
        final baseY = math.max(top - h * 0.02, h * 0.16);
        final tipY = math.max(baseY - h * 0.12, h * 0.05);
        final sway = math.sin(t * 2) * unit * 0.01;
        final stroke = Paint()
          ..color = col
          ..strokeWidth = math.max(3, unit * 0.008)
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(Offset(cx, baseY), Offset(cx + sway, tipY), stroke);
        final glow = 0.6 + 0.4 * math.sin(t * 4).abs();
        canvas.drawCircle(Offset(cx + sway, tipY), unit * 0.022, Paint()..color = col.withValues(alpha: glow));
        canvas.drawCircle(Offset(cx + sway - unit * 0.006, tipY - unit * 0.006), unit * 0.006,
            Paint()..color = Colors.white.withValues(alpha: 0.7));
        break;
      case 'bow':
        final y = math.max(top - h * 0.08, h * 0.06);
        final bx = rc.dx + eyeW * 0.6;
        final s = unit * 0.05;
        final l = Path()
          ..moveTo(bx, y)
          ..lineTo(bx - s * 1.4, y - s * 0.8)
          ..lineTo(bx - s * 1.4, y + s * 0.8)
          ..close();
        final r = Path()
          ..moveTo(bx, y)
          ..lineTo(bx + s * 1.4, y - s * 0.8)
          ..lineTo(bx + s * 1.4, y + s * 0.8)
          ..close();
        canvas.drawPath(l, fill);
        canvas.drawPath(r, fill);
        canvas.drawCircle(Offset(bx, y), s * 0.4, dark);
        break;
      case 'glasses':
        final stroke = Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(3, unit * 0.01);
        final rw = eyeW * 1.7, rh = math.min(eyeH * 1.05, eyeW * 1.7);
        for (final c in [lc, rc]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: rw, height: rh), Radius.circular(rw * 0.3)),
            stroke,
          );
        }
        canvas.drawLine(Offset(lc.dx + rw / 2, lc.dy - rh * 0.15), Offset(rc.dx - rw / 2, rc.dy - rh * 0.15), stroke);
        break;
      case 'headphones':
        final stroke = Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(4, unit * 0.022)
          ..strokeCap = StrokeCap.round;
        final r = span * 0.78;
        final cy = lc.dy + eyeH * 0.1;
        canvas.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r), math.pi * 1.08, math.pi * 0.84, false, stroke);
        for (final side in [-1, 1]) {
          final ang = side < 0 ? math.pi * 1.08 : math.pi * 1.92;
          final p = Offset(cx + math.cos(ang) * r, cy + math.sin(ang) * r);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: p + Offset(0, unit * 0.05), width: unit * 0.06, height: unit * 0.13),
              Radius.circular(unit * 0.025),
            ),
            fill,
          );
        }
        break;
      case 'partyHat':
        final baseY = math.max(top - h * 0.02, h * 0.18);
        final hx = cx + span * 0.18;
        final hh = math.min(unit * 0.2, (baseY - h * 0.04) / math.cos(0.25));
        final hw = hh * 0.65;
        canvas.save();
        canvas.translate(hx, baseY);
        canvas.rotate(0.25);
        final hat = Path()
          ..moveTo(-hw / 2, 0)
          ..lineTo(0, -hh)
          ..lineTo(hw / 2, 0)
          ..close();
        canvas.drawPath(hat, fill);
        canvas.save();
        canvas.clipPath(hat);
        final stripe = Paint()..color = Colors.white.withValues(alpha: 0.6);
        for (int i = 0; i < 4; i++) {
          canvas.drawRect(Rect.fromLTWH(-hw, -hh * (0.15 + i * 0.25), hw * 2, hh * 0.08), stripe);
        }
        canvas.restore();
        canvas.drawCircle(Offset(0, -hh), unit * 0.02, Paint()..color = const Color(0xFFFFD166));
        canvas.restore();
        break;
      case 'crown':
        final baseY = math.max(top - h * 0.02, h * 0.16);
        final cw = span * 0.5, ch = math.min(unit * 0.1, baseY - h * 0.04);
        final path = Path()..moveTo(cx - cw / 2, baseY);
        const pts = 5;
        for (int i = 0; i <= pts * 2; i++) {
          final x = cx - cw / 2 + cw * i / (pts * 2);
          final y = i.isEven ? baseY - ch : baseY - ch * 0.45;
          path.lineTo(x, y);
        }
        path
          ..lineTo(cx + cw / 2, baseY)
          ..close();
        canvas.drawPath(path, fill);
        for (int i = 0; i <= pts; i++) {
          canvas.drawCircle(Offset(cx - cw / 2 + cw * i / pts, baseY - ch), unit * 0.008, Paint()..color = Colors.white);
        }
        break;
      case 'gradCap':
        final baseY = math.max(top - h * 0.07, h * 0.13);
        final bw = span * 0.62, bh = unit * 0.045;
        final board = Path()
          ..moveTo(cx - bw / 2, baseY)
          ..lineTo(cx, baseY - bh)
          ..lineTo(cx + bw / 2, baseY)
          ..lineTo(cx, baseY + bh)
          ..close();
        canvas.drawRect(Rect.fromCenter(center: Offset(cx, baseY + bh * 0.9), width: bw * 0.45, height: bh * 1.4), dark);
        canvas.drawPath(board, fill);
        final tassel = Paint()
          ..color = const Color(0xFFFFD166)
          ..strokeWidth = math.max(2, unit * 0.005)
          ..strokeCap = StrokeCap.round;
        final sway = math.sin(t * 1.8) * unit * 0.008;
        canvas.drawLine(Offset(cx, baseY), Offset(cx + bw * 0.42, baseY + bh * 0.2), tassel);
        canvas.drawLine(Offset(cx + bw * 0.42, baseY + bh * 0.2), Offset(cx + bw * 0.42 + sway, baseY + bh * 2.4), tassel);
        canvas.drawCircle(Offset(cx + bw * 0.42 + sway, baseY + bh * 2.5), unit * 0.008, tassel);
        break;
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
    if (c.eyeOutline && layerPaint == null) {
      canvas.drawPath(
        _eyePath(c.eyeShape, rect.inflate(size.height * c.eyeOutlineWidth * 0.5)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, size.height * c.eyeOutlineWidth)
          ..color = c.eyeOutlineColor,
      );
    }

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
    final cx = w / 2 + c.mouthOffsetX * w;
    final cy = c.mouthY * h + bob;
    final th = math.max(3.0, c.mouthThickness * h);
    final left = cx - mw / 2, right = cx + mw / 2;
    // Ağzın aşağı inebileceği en çok yer: yüz kutusunun alt kenarı. Böylece ağız açılınca
    // ekrandan, dinleme göstergesinden ya da altyazıdan taşmaz.
    final room = math.max(th, h - cy - th);
    final depthK = c.mouthDepth;

    final mouthColor = _tint(c.mouthColor);
    if (c.mouthGlow && c.glow) {
      canvas.saveLayer(null, Paint()
        ..imageFilter = ui.ImageFilter.blur(sigmaX: th * 1.2, sigmaY: th * 1.2, tileMode: TileMode.decal)
        ..color = Colors.white.withValues(alpha: 0.6));
      _drawMouthShape(canvas, c.mouthStyle, cx, cy, mw, th, left, right, open, speech, curve, room, depthK,
          mouthColor, null);
      canvas.restore();
    }
    _drawMouthShape(canvas, c.mouthStyle, cx, cy, mw, th, left, right, open, speech, curve, room, depthK,
        mouthColor, c.mouthAutoInner ? Color.lerp(c.bgBottom, Colors.black, 0.55)! : c.mouthInnerColor);
  }

  void _drawMouthShape(Canvas canvas, String style, double cx, double cy, double mw, double th, double left,
      double right, double open, double speech, double curve, double room, double depthK, Color mouthColor,
      Color? innerColor) {
    final c = config;
    final stroke = Paint()
      ..color = mouthColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = th
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final inner = Paint()..color = innerColor ?? mouthColor;
    // Parlama katmanında yalnız çizgiler çizilir
    final fillInner = innerColor != null;
    double cap(double v) => math.min(v, room);

    switch (style) {
      case 'line':
        if (open < 0.08) {
          final bend = curve * mw * 0.12;
          final path = Path()
            ..moveTo(left, cy - bend * 0.3)
            ..quadraticBezierTo(cx, cy + bend, right, cy - bend * 0.3);
          canvas.drawPath(path, stroke);
        } else {
          final hgt = cap(th + open * mw * 0.3 * depthK);
          final r = RRect.fromRectAndRadius(
            Rect.fromLTWH(left, cy - th / 2, mw, hgt),
            Radius.circular(math.min(hgt, mw) / 2),
          );
          if (fillInner) canvas.drawRRect(r, inner);
          canvas.drawRRect(r, stroke);
        }
        break;

      case 'open':
        final ow = mw * (0.35 + open * 0.25);
        final oh = math.min(mw * (0.12 + open * 0.38) * depthK, room * 2);
        final r = Rect.fromCenter(center: Offset(cx, cy), width: ow, height: oh);
        if (fillInner) canvas.drawOval(r, inner);
        canvas.drawOval(r, stroke);
        break;

      case 'bars':
        const n = 9;
        final gap = mw / n;
        final bw = gap * 0.55;
        final barPaint = Paint()..color = mouthColor;
        for (int i = 0; i < n; i++) {
          final x = left + gap * (i + 0.5);
          final rel = (i - (n - 1) / 2) / ((n - 1) / 2); // -1..1
          final shape = 1 - rel * rel; // ortası yüksek
          final wobble = 0.55 + 0.45 * math.sin(anim.t * 11 + i * 1.7).abs();
          final base = th * 0.9;
          final speak = speech * mw * 0.32 * depthK * (0.35 + shape * 0.65) * wobble;
          final idleCurve = -curve * rel * rel * mw * 0.08; // gülümseme kavisi
          final bh = math.min(base + speak + (open - speech).clamp(0.0, 1.0) * mw * 0.2 * depthK * shape, room * 2);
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
        final amp = math.min(th * 0.4 + open * mw * 0.12 * depthK, room);
        for (int i = 0; i <= 60; i++) {
          final p = i / 60;
          final x = left + p * mw;
          final env = math.sin(p * math.pi);
          final smileY = curve * (1 - math.pow(2 * p - 1, 2)) * mw * 0.12;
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
        final dip = s * 0.45 * (0.4 + curve.abs() * 0.6);
        final path = Path()
          ..moveTo(cx - s, cy - s * 0.12)
          ..quadraticBezierTo(cx - s * 0.5, cy + dip, cx, cy)
          ..quadraticBezierTo(cx + s * 0.5, cy + dip, cx + s, cy - s * 0.12);
        if (open > 0.08) {
          final oh = math.min(s * 0.25 + open * s * 0.6 * depthK, room);
          final r = Rect.fromLTWH(cx - s * 0.35, cy + s * 0.15, s * 0.7, oh);
          if (fillInner) canvas.drawOval(r, inner);
          canvas.drawOval(r, stroke..strokeWidth = th * 0.8);
          stroke.strokeWidth = th;
        }
        canvas.drawPath(path, stroke);
        break;

      case 'smile':
      default:
        final bend = curve * mw * 0.28;
        final yEnd = cy - bend * 0.25;
        if (open < 0.08) {
          final path = Path()
            ..moveTo(left, yEnd)
            ..quadraticBezierTo(cx, cy + bend, right, yEnd);
          canvas.drawPath(path, stroke);
        } else {
          // Üst dudak hafif kavisli, alt kısım yuvarlak "D" biçiminde; derinlik yüz kutusuyla sınırlı
          final l = left + mw * 0.05 * open, r = right - mw * 0.05 * open;
          final topMid = yEnd + (bend * 0.35 + bend * 0.25) * 0.5;
          final want = math.max(topMid + th * 1.5, cy + bend * 0.5 + open * mw * 0.32 * depthK);
          final bottom = math.min(want, cy + room);
          final ctrl = yEnd + (bottom - yEnd) / 0.75;
          final path = Path()
            ..moveTo(l, yEnd)
            ..quadraticBezierTo(cx, cy + bend * 0.35, r, yEnd)
            ..cubicTo(r - (r - l) * 0.02, ctrl, l + (r - l) * 0.02, ctrl, l, yEnd)
            ..close();
          if (fillInner) {
            canvas.drawPath(path, inner);
            if (c.mouthTongue && bottom - topMid > th * 2.5) {
              final mouthH = bottom - topMid;
              canvas.save();
              canvas.clipPath(path);
              canvas.drawOval(
                Rect.fromCenter(center: Offset(cx, bottom - mouthH * 0.12), width: (r - l) * 0.5, height: mouthH * 0.55),
                Paint()..color = const Color(0xFFFF6F91).withValues(alpha: 0.85),
              );
              canvas.restore();
            }
          }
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
              _eye.withValues(alpha: (1 - p) * 0.9));
        }
        break;
      case Emotion.music:
        for (int i = 0; i < 4; i++) {
          final p = ((t * 0.3) + i / 4) % 1.0;
          final leftSide = i.isEven;
          final x = (leftSide ? lc.dx - eyeW * 1.4 : rc.dx + eyeW * 1.4) + math.sin(t * 2 + i) * unit * 0.02;
          final y = h * 0.85 - p * h * 0.75;
          _text(canvas, i % 3 == 0 ? '♫' : '♪', Offset(x, y), unit * 0.05,
              _eye.withValues(alpha: math.sin(p * math.pi) * 0.9));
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
            Paint()..color = _eye.withValues(alpha: a),
          );
        }
        break;
      case Emotion.surprised:
        _text(canvas, '!', Offset(rc.dx + eyeW * 1.1, rc.dy - eyeH * 0.6), unit * 0.07,
            _eye.withValues(alpha: 0.5 + 0.5 * math.sin(t * 8).abs()));
        break;
      case Emotion.confused:
        _text(canvas, '?', Offset(rc.dx + eyeW * 1.1, rc.dy - eyeH * 0.6), unit * 0.07,
            _eye.withValues(alpha: 0.8));
        break;
      default:
        break;
    }
  }

  void _drawListening(Canvas canvas, Rect band) {
    final cx = band.center.dx, cy = band.center.dy;
    final u = band.height; // göstergenin her ölçüsü şeridin yüksekliğine göre
    final level = anim.mic;
    final p = Paint()..color = _eye.withValues(alpha: 0.85);
    const n = 5;
    for (int i = 0; i < n; i++) {
      final rel = (i - 2).abs();
      final bh = u * 0.10 + level * u * 0.45 * (1 - rel * 0.25) * (0.6 + 0.4 * math.sin(anim.t * 12 + i));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx + (i - 2) * u * 0.16, cy), width: u * 0.08, height: bh),
          Radius.circular(u * 0.04),
        ),
        p,
      );
    }
    final pulse = (anim.t * 1.2) % 1.0;
    canvas.drawCircle(
      Offset(cx, cy),
      u * (0.34 + pulse * 0.12),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, u * 0.025)
        ..color = _eye.withValues(alpha: (1 - pulse) * 0.5),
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
      oldDelegate.config != config ||
      oldDelegate.emotion != emotion ||
      oldDelegate.listening != listening ||
      oldDelegate.party != party ||
      oldDelegate.bottomReserve != bottomReserve ||
      oldDelegate.topReserve != topReserve;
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


/// Yüzün ekrandaki yeri. Saf hesaplama; test edilebilir.
class FaceLayout {
  /// Gözlerin, ağzın ve süslerin çizildiği kutu.
  final Rect face;

  /// Dinleme göstergesinin şeridi (yüzün altında, yüze değmez).
  final Rect indicator;

  const FaceLayout(this.face, this.indicator);

  /// En geniş yüz oranı; daha geniş ekranda yanlarda boşluk kalır.
  static const double maxAspect = 1.6;

  static FaceLayout compute(Size size, FaceConfig c, {double bottomReserve = 0, double topReserve = 0}) {
    final w = size.width, h = size.height;
    final short = math.min(w, h);
    // Güvenli kenar boşluğu (çerçeve açıksa çerçevenin içi)
    final frame = c.frame ? c.frameWidth * short : 0.0;
    final margin = short * 0.04 + frame;
    // Dinleme göstergesi şeridi: altta en az ekranın %11'i, altyazı alanı daha büyükse o
    final band = math.max(h * 0.11, math.min(bottomReserve, h * 0.35));
    final top = margin + math.min(topReserve, h * 0.2);
    final area = Rect.fromLTRB(margin, top, w - margin, h - margin - band);
    if (area.width <= 0 || area.height <= 0) {
      return FaceLayout(Offset.zero & size, Rect.fromLTWH(0, h - band, w, band));
    }
    final aspect = (area.width / area.height).clamp(1.0, maxAspect);
    var bw = area.width, bh = area.width / aspect;
    if (bh > area.height) {
      bh = area.height;
      bw = bh * aspect;
    }
    // Ayarlardaki büyütme: kutu ekrandan taşmayacak kadar büyüyebilir
    final fit = math.min(w / bw, (h - band) / bh);
    final scale = math.min(c.faceScale, fit);
    bw *= scale;
    bh *= scale;
    var cx = area.center.dx + c.faceOffsetX * w;
    var cy = area.center.dy + c.faceOffsetY * h;
    cx = cx.clamp(bw / 2, math.max(bw / 2, w - bw / 2)).toDouble();
    cy = cy.clamp(bh / 2, math.max(bh / 2, h - band - bh / 2)).toDouble();
    final face = Rect.fromCenter(center: Offset(cx, cy), width: bw, height: bh);
    final ind = Rect.fromLTWH(0, h - margin - band, w, band);
    return FaceLayout(face, Rect.fromCenter(center: ind.center, width: band * 2.2, height: math.min(band, h * 0.11)));
  }
}
