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
  double mouthSmile; // gülüş kavisi çarpanı 0..2 (0 düz, 1 normal, 2 kocaman gülüş)
  double mouthTalk; // konuşurken ne kadar açılacağı 0.2..1.5
  double mouthRestOpen; // dururken hafif aralık 0..0.6
  double mouthDepth; // açık ağzın derinliği (dikey uzama) 0.5..2
  double mouthOffsetX; // yatay kaydırma -0.25..0.25
  bool mouthAutoInner; // ağız içi rengi arka plandan otomatik
  Color mouthInnerColor;
  bool mouthTongue; // açık ağızda dil
  bool mouthGlow; // ağız da gözler gibi parlasın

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

  // Arka plan ayrıntıları
  String bgStyle; // gradient, radial, solid, image, party
  String bgImage; // images klasöründeki dosya adı (bgStyle == image)
  double bgImageDim; // resmin üstüne koyulan karartma 0..0.9
  bool vignette; // kenarları hafifçe karart
  String particles; // none, stars, bubbles, snow, hearts, confetti, sparkles
  Color particleColor;
  double particleAmount; // 0..1
  double particleSpeed; // 0.2..3
  bool frame; // ekran kenarında robot kafası çerçevesi
  Color frameColor;
  double frameWidth; // kısa kenara oran
  double frameRadius; // kısa kenara oran
  bool musicParty; // müzik çalarken renkli ışıklar
  bool specialDayParty; // özel günde / doğum gününde şapka ve konfeti

  // Gece görünümü
  bool autoNight;
  String nightStart;
  String nightEnd;
  Color nightBgTop;
  Color nightBgBottom;
  Color nightEyeColor;

  // Yerleşim (yüzü tabletin robot gövdesindeki yerine oturtmak için)
  double faceScale; // 0.5..1.6
  double faceOffsetX; // -0.4..0.4 (genişliğe oran)
  double faceOffsetY; // -0.4..0.4 (yüksekliğe oran)
  bool flip; // tablet ters takıldıysa yüzü 180° çevir

  // Ayrıntılar
  bool eyeOutline;
  Color eyeOutlineColor;
  double eyeOutlineWidth; // yüksekliğe oran
  double expressionStrength; // 0.3..1.6 ifadelerin abartısı
  bool emotionColors; // duyguya göre göz rengi değişsin
  Map<String, Color> emotionEyeColors;
  String accessory; // none, antenna, bow, glasses, headphones, partyHat, crown, gradCap
  Color accessoryColor;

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
    this.mouthSmile = 1.0,
    this.mouthTalk = 0.7,
    this.mouthRestOpen = 0.0,
    this.mouthDepth = 1.0,
    this.mouthOffsetX = 0.0,
    this.mouthAutoInner = true,
    this.mouthInnerColor = const Color(0xFF061238),
    this.mouthTongue = true,
    this.mouthGlow = false,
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
    this.bgStyle = 'gradient',
    this.bgImage = '',
    this.bgImageDim = 0.35,
    this.vignette = true,
    this.particles = 'none',
    this.particleColor = const Color(0xFFFFFFFF),
    this.particleAmount = 0.5,
    this.particleSpeed = 1.0,
    this.frame = false,
    this.frameColor = const Color(0xFFE0E6F0),
    this.frameWidth = 0.025,
    this.frameRadius = 0.08,
    this.musicParty = true,
    this.specialDayParty = true,
    this.autoNight = false,
    this.nightStart = '19:00',
    this.nightEnd = '07:00',
    this.nightBgTop = const Color(0xFF000000),
    this.nightBgBottom = const Color(0xFF070A18),
    this.nightEyeColor = const Color(0xFF3C7FA0),
    this.faceScale = 1.0,
    this.faceOffsetX = 0,
    this.faceOffsetY = 0,
    this.flip = false,
    this.eyeOutline = false,
    this.eyeOutlineColor = const Color(0xFFFFFFFF),
    this.eyeOutlineWidth = 0.008,
    this.expressionStrength = 1.0,
    this.emotionColors = false,
    Map<String, Color>? emotionEyeColors,
    this.accessory = 'none',
    this.accessoryColor = const Color(0xFFFF6F61),
  }) : emotionEyeColors = emotionEyeColors ?? Map.of(defaultEmotionEyeColors);

  static const Map<String, Color> defaultEmotionEyeColors = {
    'happy': Color(0xFF7CF5C4),
    'laughing': Color(0xFFFFE066),
    'love': Color(0xFFFF7EB6),
    'surprised': Color(0xFFFFB347),
    'sad': Color(0xFF7AA7FF),
    'thinking': Color(0xFFB59CFF),
    'confused': Color(0xFFC3A6FF),
    'music': Color(0xFFFF9FF3),
  };

  /// Gece saatinde mi?
  bool isNight(DateTime t) {
    if (!autoNight) return false;
    int m(String hhmm) {
      final p = hhmm.split(':');
      return (int.tryParse(p.isNotEmpty ? p[0] : '') ?? 0) * 60 + (int.tryParse(p.length > 1 ? p[1] : '') ?? 0);
    }

    final s = m(nightStart), e = m(nightEnd), n = t.hour * 60 + t.minute;
    if (s == e) return false;
    return s < e ? (n >= s && n < e) : (n >= s || n < e);
  }

  /// O an ekranda kullanılacak görünüm (gece saatinde gece renkleri).
  FaceConfig forTime(DateTime t) {
    if (!isNight(t)) return this;
    final c = copy();
    c.bgTop = nightBgTop;
    c.bgBottom = nightBgBottom;
    c.eyeColor = nightEyeColor;
    c.mouthColor = nightEyeColor;
    c.browColor = nightEyeColor;
    c.glowStrength = glowStrength * 0.5;
    c.particles = particles == 'none' ? 'none' : 'stars';
    if (c.bgStyle == 'party') c.bgStyle = 'gradient';
    return c;
  }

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
        'mouthSmile': mouthSmile,
        'mouthTalk': mouthTalk,
        'mouthRestOpen': mouthRestOpen,
        'mouthDepth': mouthDepth,
        'mouthOffsetX': mouthOffsetX,
        'mouthAutoInner': mouthAutoInner,
        'mouthInnerColor': colorToHex(mouthInnerColor),
        'mouthTongue': mouthTongue,
        'mouthGlow': mouthGlow,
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
        'bgStyle': bgStyle,
        'bgImage': bgImage,
        'bgImageDim': bgImageDim,
        'vignette': vignette,
        'particles': particles,
        'particleColor': colorToHex(particleColor),
        'particleAmount': particleAmount,
        'particleSpeed': particleSpeed,
        'frame': frame,
        'frameColor': colorToHex(frameColor),
        'frameWidth': frameWidth,
        'frameRadius': frameRadius,
        'musicParty': musicParty,
        'specialDayParty': specialDayParty,
        'autoNight': autoNight,
        'nightStart': nightStart,
        'nightEnd': nightEnd,
        'nightBgTop': colorToHex(nightBgTop),
        'nightBgBottom': colorToHex(nightBgBottom),
        'nightEyeColor': colorToHex(nightEyeColor),
        'faceScale': faceScale,
        'faceOffsetX': faceOffsetX,
        'faceOffsetY': faceOffsetY,
        'flip': flip,
        'eyeOutline': eyeOutline,
        'eyeOutlineColor': colorToHex(eyeOutlineColor),
        'eyeOutlineWidth': eyeOutlineWidth,
        'expressionStrength': expressionStrength,
        'emotionColors': emotionColors,
        'emotionEyeColors': emotionEyeColors.map((k, v) => MapEntry(k, colorToHex(v))),
        'accessory': accessory,
        'accessoryColor': colorToHex(accessoryColor),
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
      mouthSmile: _d(j['mouthSmile'], d.mouthSmile).clamp(0.0, 2.0),
      mouthTalk: _d(j['mouthTalk'], d.mouthTalk).clamp(0.2, 1.5),
      mouthRestOpen: _d(j['mouthRestOpen'], d.mouthRestOpen).clamp(0.0, 0.6),
      mouthDepth: _d(j['mouthDepth'], d.mouthDepth).clamp(0.5, 2.0),
      mouthOffsetX: _d(j['mouthOffsetX'], d.mouthOffsetX).clamp(-0.25, 0.25),
      mouthAutoInner: _b(j['mouthAutoInner'], d.mouthAutoInner),
      mouthInnerColor: colorFromHex(j['mouthInnerColor'], d.mouthInnerColor),
      mouthTongue: _b(j['mouthTongue'], d.mouthTongue),
      mouthGlow: _b(j['mouthGlow'], d.mouthGlow),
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
      bgStyle: _oneOf(j['bgStyle'], bgStyleLabels.keys, d.bgStyle),
      bgImage: _s(j['bgImage'], d.bgImage),
      bgImageDim: _d(j['bgImageDim'], d.bgImageDim).clamp(0.0, 0.9),
      vignette: _b(j['vignette'], d.vignette),
      particles: _oneOf(j['particles'], particleLabels.keys, d.particles),
      particleColor: colorFromHex(j['particleColor'], d.particleColor),
      particleAmount: _d(j['particleAmount'], d.particleAmount).clamp(0.0, 1.0),
      particleSpeed: _d(j['particleSpeed'], d.particleSpeed).clamp(0.2, 3.0),
      frame: _b(j['frame'], d.frame),
      frameColor: colorFromHex(j['frameColor'], d.frameColor),
      frameWidth: _d(j['frameWidth'], d.frameWidth).clamp(0.005, 0.1),
      frameRadius: _d(j['frameRadius'], d.frameRadius).clamp(0.0, 0.3),
      musicParty: _b(j['musicParty'], d.musicParty),
      specialDayParty: _b(j['specialDayParty'], d.specialDayParty),
      autoNight: _b(j['autoNight'], d.autoNight),
      nightStart: _s(j['nightStart'], d.nightStart),
      nightEnd: _s(j['nightEnd'], d.nightEnd),
      nightBgTop: colorFromHex(j['nightBgTop'], d.nightBgTop),
      nightBgBottom: colorFromHex(j['nightBgBottom'], d.nightBgBottom),
      nightEyeColor: colorFromHex(j['nightEyeColor'], d.nightEyeColor),
      faceScale: _d(j['faceScale'], d.faceScale).clamp(0.5, 1.6),
      faceOffsetX: _d(j['faceOffsetX'], d.faceOffsetX).clamp(-0.4, 0.4),
      faceOffsetY: _d(j['faceOffsetY'], d.faceOffsetY).clamp(-0.4, 0.4),
      flip: _b(j['flip'], d.flip),
      eyeOutline: _b(j['eyeOutline'], d.eyeOutline),
      eyeOutlineColor: colorFromHex(j['eyeOutlineColor'], d.eyeOutlineColor),
      eyeOutlineWidth: _d(j['eyeOutlineWidth'], d.eyeOutlineWidth).clamp(0.002, 0.03),
      expressionStrength: _d(j['expressionStrength'], d.expressionStrength).clamp(0.3, 1.6),
      emotionColors: _b(j['emotionColors'], d.emotionColors),
      emotionEyeColors: {
        ...defaultEmotionEyeColors,
        if (j['emotionEyeColors'] is Map)
          for (final e in (j['emotionEyeColors'] as Map).entries)
            if (e.key is String) e.key as String: colorFromHex(e.value, defaultEmotionEyeColors[e.key] ?? d.eyeColor),
      },
      accessory: _oneOf(j['accessory'], accessoryLabels.keys, d.accessory),
      accessoryColor: colorFromHex(j['accessoryColor'], d.accessoryColor),
    );
  }

  static String _oneOf(dynamic v, Iterable<String> allowed, String def) =>
      v is String && allowed.contains(v) ? v : def;

  static const Map<String, String> bgStyleLabels = {
    'gradient': 'Yukarıdan aşağı geçişli',
    'radial': 'Ortadan parlayan',
    'solid': 'Düz renk',
    'image': 'Resim',
    'party': 'Renkli ışıklar (sürekli)',
  };

  static const Map<String, String> particleLabels = {
    'none': 'Yok',
    'stars': 'Yıldızlar',
    'bubbles': 'Baloncuklar',
    'snow': 'Kar',
    'hearts': 'Kalpler',
    'confetti': 'Konfeti',
    'sparkles': 'Işıltılar',
  };

  static const Map<String, String> accessoryLabels = {
    'none': 'Yok',
    'antenna': 'Anten',
    'bow': 'Fiyonk',
    'glasses': 'Gözlük',
    'headphones': 'Kulaklık',
    'partyHat': 'Parti şapkası',
    'crown': 'Taç',
    'gradCap': 'Mezuniyet kepi',
  };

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
        'Uzay Kaşifi': FaceConfig(
          bgStyle: 'radial',
          bgTop: const Color(0xFF1B1446),
          bgBottom: const Color(0xFF05030F),
          eyeColor: const Color(0xFF9EF0FF),
          mouthColor: const Color(0xFF9EF0FF),
          particles: 'stars',
          particleColor: const Color(0xFFFFFFFF),
          particleAmount: 0.7,
          accessory: 'antenna',
          accessoryColor: const Color(0xFF9EF0FF),
        ),
        'Kış Masalı': FaceConfig(
          bgTop: const Color(0xFF2A4C7D),
          bgBottom: const Color(0xFF9CC3E6),
          eyeShape: 'oval',
          eyeColor: const Color(0xFFFFFFFF),
          mouthColor: const Color(0xFFFFFFFF),
          particles: 'snow',
          particleAmount: 0.6,
          particleSpeed: 0.7,
          cheekColor: const Color(0x88FF8FB1),
        ),
        'Okul Dostu': FaceConfig(
          bgTop: const Color(0xFF0B3D2E),
          bgBottom: const Color(0xFF14694F),
          eyeShape: 'rounded',
          eyeColor: const Color(0xFFFFF7D6),
          mouthColor: const Color(0xFFFFF7D6),
          brows: true,
          browColor: const Color(0xFFFFF7D6),
          accessory: 'gradCap',
          accessoryColor: const Color(0xFF101010),
          emotionColors: true,
        ),
        'Kaporta Çerçeveli': FaceConfig(
          frame: true,
          frameColor: const Color(0xFFDCE3EE),
          frameWidth: 0.03,
          frameRadius: 0.12,
          eyeOutline: true,
          eyeOutlineColor: const Color(0xFFFFFFFF),
          emotionColors: true,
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

  /// Abartılı ifadede değerleri anlamlı sınırlarda tutar.
  FacePose clamped() => FacePose(
        openness: openness.clamp(0.0, 1.0),
        smileEyes: smileEyes.clamp(0.0, 1.0),
        scale: scale.clamp(0.6, 1.5),
        tilt: tilt.clamp(-1.0, 1.0),
        mouthCurve: mouthCurve.clamp(-1.0, 1.0),
        mouthOpen: mouthOpen.clamp(0.0, 1.0),
        browRaise: browRaise.clamp(-1.0, 1.0),
        gazeX: gazeX.clamp(-1.0, 1.0),
        gazeY: gazeY.clamp(-1.0, 1.0),
      );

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
