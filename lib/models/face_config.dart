import 'dart:ui';

/// Renk yardımcıları: profillerde renkler okunabilir olsun diye "#RRGGBB" olarak saklanır.
Color colorFromHex(dynamic value, Color fallback) {
  if (value is int) return Color(value);
  if (value is! String) return fallback;
  var hex = value.trim().replaceAll('#', '');
  if (hex.length == 6) hex = 'FF$hex';
  if (hex.length != 8) return fallback;
  final parsed = int.tryParse(hex, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

String colorToHex(Color c) {
  // ignore: deprecated_member_use
  final v = c.value;
  final alpha = (v >> 24) & 0xFF;
  final rgb = (v & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
  if (alpha == 0xFF) return '#$rgb';
  return '#${alpha.toRadixString(16).padLeft(2, '0').toUpperCase()}$rgb';
}

double _d(dynamic v, double def) => v is num ? v.toDouble() : def;
bool _b(dynamic v, bool def) => v is bool ? v : def;
String _s(dynamic v, String def) => v is String ? v : def;

/// Robot yüzünün gösterebildiği duygular.
enum Emotion {
  neutral,
  happy,
  laughing,
  love,
  surprised,
  sad,
  thinking,
  listening,
  sleeping,
  music,
  confused,
  wink,
}

Emotion emotionFromName(String? name, [Emotion def = Emotion.neutral]) {
  if (name == null || name.isEmpty) return def;
  for (final e in Emotion.values) {
    if (e.name == name) return e;
  }
  return def;
}

const Map<Emotion, String> emotionLabels = {
  Emotion.neutral: 'Normal',
  Emotion.happy: 'Mutlu',
  Emotion.laughing: 'Gülüyor',
  Emotion.love: 'Sevgi',
  Emotion.surprised: 'Şaşkın',
  Emotion.sad: 'Üzgün',
  Emotion.thinking: 'Düşünüyor',
  Emotion.listening: 'Dinliyor',
  Emotion.sleeping: 'Uyuyor',
  Emotion.music: 'Müzik / Dans',
  Emotion.confused: 'Kafası karışık',
  Emotion.wink: 'Göz kırpıyor',
};

/// Tam ekran robot yüzünün tüm ayarları.
/// Ölçüler ekran boyutuna göre oran olarak tutulur, böylece her tablete uyar.
class FaceConfig {
  // Arka plan
  Color bgTop;
  Color bgBottom;

  // Gözler
  String eyeShape; // pill, circle, oval, rounded, square, diamond
  Color eyeColor;
  double eyeWidth; // ekran genişliğine oran
  double eyeHeight; // ekran yüksekliğine oran
  double eyeSpacing; // iki göz merkezi arası, genişliğe oran
  double eyeY; // göz merkezinin dikey konumu, yüksekliğe oran
  bool pupils;
  Color pupilColor;
  double pupilSize; // göze oran
  bool highlights; // gözlerde parlak nokta

  // Kaşlar
  bool brows;
  Color browColor;
  double browThickness; // yüksekliğe oran

  // Ağız
  String mouthStyle; // smile, line, open, bars, wave, cat, none
  Color mouthColor;
  double mouthWidth; // genişliğe oran
  double mouthY; // yüksekliğe oran
  double mouthThickness; // yüksekliğe oran

  // Yanaklar ve efektler
  bool cheeks;
  Color cheekColor;
  bool glow;
  double glowStrength; // 0..1
  bool scanlines;

  // Canlılık
  double blinkMinSec;
  double blinkMaxSec;
  bool lookAround;
  bool breathe;
  double animSpeed;

  FaceConfig({
    this.bgTop = const Color(0xFF071440),
    this.bgBottom = const Color(0xFF0E2A78),
    this.eyeShape = 'pill',
    this.eyeColor = const Color(0xFF5CE1FF),
    this.eyeWidth = 0.13,
    this.eyeHeight = 0.36,
    this.eyeSpacing = 0.36,
    this.eyeY = 0.40,
    this.pupils = false,
    this.pupilColor = const Color(0xFF0A1A4A),
    this.pupilSize = 0.45,
    this.highlights = true,
    this.brows = false,
    this.browColor = const Color(0xFF5CE1FF),
    this.browThickness = 0.025,
    this.mouthStyle = 'smile',
    this.mouthColor = const Color(0xFF5CE1FF),
    this.mouthWidth = 0.20,
    this.mouthY = 0.76,
    this.mouthThickness = 0.03,
    this.cheeks = true,
    this.cheekColor = const Color(0x66FF6FA8),
    this.glow = true,
    this.glowStrength = 0.6,
    this.scanlines = false,
    this.blinkMinSec = 2.5,
    this.blinkMaxSec = 6.0,
    this.lookAround = true,
    this.breathe = true,
    this.animSpeed = 1.0,
  });

  FaceConfig copy() => FaceConfig.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'bgTop': colorToHex(bgTop),
        'bgBottom': colorToHex(bgBottom),
        'eyeShape': eyeShape,
        'eyeColor': colorToHex(eyeColor),
        'eyeWidth': eyeWidth,
        'eyeHeight': eyeHeight,
        'eyeSpacing': eyeSpacing,
        'eyeY': eyeY,
        'pupils': pupils,
        'pupilColor': colorToHex(pupilColor),
        'pupilSize': pupilSize,
        'highlights': highlights,
        'brows': brows,
        'browColor': colorToHex(browColor),
        'browThickness': browThickness,
        'mouthStyle': mouthStyle,
        'mouthColor': colorToHex(mouthColor),
        'mouthWidth': mouthWidth,
        'mouthY': mouthY,
        'mouthThickness': mouthThickness,
        'cheeks': cheeks,
        'cheekColor': colorToHex(cheekColor),
        'glow': glow,
        'glowStrength': glowStrength,
        'scanlines': scanlines,
        'blinkMinSec': blinkMinSec,
        'blinkMaxSec': blinkMaxSec,
        'lookAround': lookAround,
        'breathe': breathe,
        'animSpeed': animSpeed,
      };

  factory FaceConfig.fromJson(Map<String, dynamic>? j) {
    final d = FaceConfig();
    if (j == null) return d;
    return FaceConfig(
      bgTop: colorFromHex(j['bgTop'], d.bgTop),
      bgBottom: colorFromHex(j['bgBottom'], d.bgBottom),
      eyeShape: _s(j['eyeShape'], d.eyeShape),
      eyeColor: colorFromHex(j['eyeColor'], d.eyeColor),
      eyeWidth: _d(j['eyeWidth'], d.eyeWidth).clamp(0.03, 0.35),
      eyeHeight: _d(j['eyeHeight'], d.eyeHeight).clamp(0.05, 0.6),
      eyeSpacing: _d(j['eyeSpacing'], d.eyeSpacing).clamp(0.1, 0.8),
      eyeY: _d(j['eyeY'], d.eyeY).clamp(0.15, 0.7),
      pupils: _b(j['pupils'], d.pupils),
      pupilColor: colorFromHex(j['pupilColor'], d.pupilColor),
      pupilSize: _d(j['pupilSize'], d.pupilSize).clamp(0.15, 0.9),
      highlights: _b(j['highlights'], d.highlights),
      brows: _b(j['brows'], d.brows),
      browColor: colorFromHex(j['browColor'], d.browColor),
      browThickness: _d(j['browThickness'], d.browThickness).clamp(0.005, 0.08),
      mouthStyle: _s(j['mouthStyle'], d.mouthStyle),
      mouthColor: colorFromHex(j['mouthColor'], d.mouthColor),
      mouthWidth: _d(j['mouthWidth'], d.mouthWidth).clamp(0.05, 0.6),
      mouthY: _d(j['mouthY'], d.mouthY).clamp(0.5, 0.95),
      mouthThickness: _d(j['mouthThickness'], d.mouthThickness).clamp(0.005, 0.08),
      cheeks: _b(j['cheeks'], d.cheeks),
      cheekColor: colorFromHex(j['cheekColor'], d.cheekColor),
      glow: _b(j['glow'], d.glow),
      glowStrength: _d(j['glowStrength'], d.glowStrength).clamp(0.0, 1.0),
      scanlines: _b(j['scanlines'], d.scanlines),
      blinkMinSec: _d(j['blinkMinSec'], d.blinkMinSec).clamp(0.5, 30.0),
      blinkMaxSec: _d(j['blinkMaxSec'], d.blinkMaxSec).clamp(0.5, 60.0),
      lookAround: _b(j['lookAround'], d.lookAround),
      breathe: _b(j['breathe'], d.breathe),
      animSpeed: _d(j['animSpeed'], d.animSpeed).clamp(0.3, 3.0),
    );
  }

  static const Map<String, String> eyeShapeLabels = {
    'pill': 'Hap (yuvarlak uçlu)',
    'circle': 'Daire',
    'oval': 'Oval',
    'rounded': 'Yuvarlak köşeli kare',
    'square': 'Kare (LED)',
    'diamond': 'Elmas',
  };

  static const Map<String, String> mouthStyleLabels = {
    'smile': 'Gülümseme',
    'line': 'Düz çizgi',
    'open': 'Açık ağız',
    'bars': 'LED çubuklar (ekolayzır)',
    'wave': 'Dalga',
    'cat': 'Kedi ağzı (w)',
    'none': 'Ağız yok',
  };

  /// Hazır yüz şablonları.
  static Map<String, FaceConfig> presets() => {
        'Mavi Robot (varsayılan)': FaceConfig(),
        'Sevimli Büyük Gözler': FaceConfig(
          bgTop: const Color(0xFF12307A),
          bgBottom: const Color(0xFF2448A8),
          eyeShape: 'circle',
          eyeColor: const Color(0xFFFFFFFF),
          eyeWidth: 0.17,
          eyeHeight: 0.40,
          eyeSpacing: 0.34,
          pupils: true,
          pupilColor: const Color(0xFF10204F),
          pupilSize: 0.55,
          highlights: true,
          brows: true,
          browColor: const Color(0xFFFFFFFF),
          mouthStyle: 'smile',
          mouthColor: const Color(0xFFFFFFFF),
          cheeks: true,
          glow: false,
        ),
        'LED Panel': FaceConfig(
          bgTop: const Color(0xFF000000),
          bgBottom: const Color(0xFF050A05),
          eyeShape: 'square',
          eyeColor: const Color(0xFF3CFF6E),
          eyeWidth: 0.12,
          eyeHeight: 0.28,
          pupils: false,
          highlights: false,
          mouthStyle: 'bars',
          mouthColor: const Color(0xFF3CFF6E),
          mouthWidth: 0.30,
          cheeks: false,
          glow: true,
          glowStrength: 0.8,
          scanlines: true,
        ),
        'Gece Modu': FaceConfig(
          bgTop: const Color(0xFF000000),
          bgBottom: const Color(0xFF0A0A14),
          eyeShape: 'oval',
          eyeColor: const Color(0xFFFFB347),
          mouthColor: const Color(0xFFFFB347),
          browColor: const Color(0xFFFFB347),
          cheeks: false,
          glowStrength: 0.4,
        ),
        'Pembe Dost': FaceConfig(
          bgTop: const Color(0xFFFFE3F1),
          bgBottom: const Color(0xFFFFC2DF),
          eyeShape: 'oval',
          eyeColor: const Color(0xFF3A1A4A),
          eyeWidth: 0.11,
          eyeHeight: 0.30,
          highlights: true,
          mouthStyle: 'cat',
          mouthColor: const Color(0xFF3A1A4A),
          cheeks: true,
          cheekColor: const Color(0x88FF5C9A),
          glow: false,
        ),
      };
}

/// Bir duygunun yüz üzerindeki karşılığı. İki poz arasında yumuşak geçiş yapılır.
class FacePose {
  final double openness; // 1 açık, 0 kapalı
  final double smileEyes; // 0..1 gözler "^ ^" kavisine döner
  final double scale; // göz boyu çarpanı
  final double tilt; // -1 üzgün, +1 kızgın (iç köşe eğimi)
  final double mouthCurve; // -1 surat, 0 düz, 1 kocaman gülüş
  final double mouthOpen; // 0..1
  final double browRaise; // -1..1
  final double gazeX; // -1..1 bakış yönü eğilimi
  final double gazeY; // -1..1

  const FacePose({
    this.openness = 1,
    this.smileEyes = 0,
    this.scale = 1,
    this.tilt = 0,
    this.mouthCurve = 0.5,
    this.mouthOpen = 0,
    this.browRaise = 0,
    this.gazeX = 0,
    this.gazeY = 0,
  });

  static FacePose lerp(FacePose a, FacePose b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return FacePose(
      openness: l(a.openness, b.openness),
      smileEyes: l(a.smileEyes, b.smileEyes),
      scale: l(a.scale, b.scale),
      tilt: l(a.tilt, b.tilt),
      mouthCurve: l(a.mouthCurve, b.mouthCurve),
      mouthOpen: l(a.mouthOpen, b.mouthOpen),
      browRaise: l(a.browRaise, b.browRaise),
      gazeX: l(a.gazeX, b.gazeX),
      gazeY: l(a.gazeY, b.gazeY),
    );
  }

  static FacePose forEmotion(Emotion e) {
    switch (e) {
      case Emotion.neutral:
        return const FacePose();
      case Emotion.happy:
        return const FacePose(smileEyes: 0.35, mouthCurve: 0.9, browRaise: 0.3);
      case Emotion.laughing:
        return const FacePose(smileEyes: 1, mouthCurve: 1, mouthOpen: 0.7, browRaise: 0.4);
      case Emotion.love:
        return const FacePose(smileEyes: 0.6, mouthCurve: 0.9, scale: 1.05, browRaise: 0.3);
      case Emotion.surprised:
        return const FacePose(scale: 1.25, mouthCurve: 0, mouthOpen: 0.9, browRaise: 1);
      case Emotion.sad:
        return const FacePose(openness: 0.75, tilt: -0.8, mouthCurve: -0.7, browRaise: -0.2, gazeY: 0.4);
      case Emotion.thinking:
        return const FacePose(openness: 0.85, mouthCurve: 0.1, gazeX: 0.7, gazeY: -0.7, browRaise: 0.5);
      case Emotion.listening:
        return const FacePose(scale: 1.1, mouthCurve: 0.35, browRaise: 0.5);
      case Emotion.sleeping:
        return const FacePose(openness: 0.0, mouthCurve: 0.15, scale: 0.95, gazeY: 0.3);
      case Emotion.music:
        return const FacePose(smileEyes: 0.9, mouthCurve: 1, mouthOpen: 0.3, browRaise: 0.4);
      case Emotion.confused:
        return const FacePose(openness: 0.9, tilt: 0.3, mouthCurve: -0.2, gazeX: -0.4, browRaise: 0.6);
      case Emotion.wink:
        return const FacePose(smileEyes: 0.3, mouthCurve: 0.9, browRaise: 0.2);
    }
  }
}
