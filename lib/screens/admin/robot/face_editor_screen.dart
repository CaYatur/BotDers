import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/face_config.dart';
import '../../../services/profile_service.dart';
import '../../../widgets/robot_face.dart';
import 'common.dart';

/// Robot yüzünü canlı önizlemeyle ayarlama ekranı.
class FaceEditorScreen extends StatefulWidget {
  const FaceEditorScreen({super.key});

  @override
  State<FaceEditorScreen> createState() => _FaceEditorScreenState();
}

class _FaceEditorScreenState extends State<FaceEditorScreen> {
  late FaceConfig _f;
  Emotion _preview = Emotion.neutral;
  bool _talking = false;
  bool _party = false;
  bool _nightPreview = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _f = context.read<ProfileService>().profile.face.copy();
  }

  void _set(VoidCallback change) {
    setState(() {
      change();
      _f = _f.copy(); // yeni nesne → önizleme yeniden çizilir
      _dirty = true;
    });
  }

  Future<void> _save() async {
    final profiles = context.read<ProfileService>();
    await profiles.update((p) => p.face = _f.copy());
    if (!mounted) return;
    setState(() => _dirty = false);
    showSnack(context, 'Yüz kaydedildi');
  }

  double _talkLevel() {
    if (!_talking) return 0;
    final t = DateTime.now().millisecondsSinceEpoch / 1000.0;
    return (0.5 + 0.5 * (((t * 7).remainder(1) - 0.5).abs() * 2)) * 0.8;
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final mode = profiles.profile.displayMode;
    final img = _f.bgStyle == 'image' ? profiles.imagePath(_f.bgImage) : null;
    final preview = AspectRatio(
      aspectRatio: 16 / 10,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(fit: StackFit.expand, children: [
          if (img != null) Image.file(File(img), fit: BoxFit.cover, gaplessPlayback: true),
          if (img == null && _f.bgStyle == 'image') Container(color: _f.bgBottom),
          RobotFace(
            config: _nightPreview
                ? (_f.copy()
                      ..nightStart = '00:00'
                      ..nightEnd = '23:59')
                    .forTime(DateTime.now())
                : _f,
            emotion: _preview,
            listening: _preview == Emotion.listening,
            mouthLevel: _talkLevel,
            micLevel: () => 0.5,
            party: _party,
          ),
        ]),
      ),
    );

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        final leave = await confirmDialog(context, 'Kaydedilmedi', 'Yaptığınız değişiklikler kaydedilmedi. Çıkılsın mı?',
            ok: 'Kaydetmeden çık');
        if (leave) {
          setState(() => _dirty = false);
          nav.pop();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F5),
        appBar: AppBar(
          title: const Text('Robot Yüzü'),
          backgroundColor: kAdminBlue,
          foregroundColor: Colors.white,
          actions: [
            TextButton.icon(
              onPressed: _dirty ? _save : null,
              icon: const Icon(Icons.save, color: Colors.white),
              label: Text('Kaydet', style: TextStyle(color: _dirty ? Colors.white : Colors.white38)),
            ),
          ],
        ),
        body: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth > 900;
          final controls = _controls(mode);
          if (wide) {
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [preview, const SizedBox(height: 12), _emotionChips()]),
                ),
              ),
              Expanded(flex: 4, child: ListView(padding: const EdgeInsets.all(16), children: controls)),
            ]);
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            preview,
            const SizedBox(height: 10),
            _emotionChips(),
            const SizedBox(height: 12),
            ...controls,
          ]);
        }),
      ),
    );
  }

  Widget _emotionChips() {
    return Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
      for (final e in Emotion.values)
        ChoiceChip(
          label: Text(emotionLabels[e] ?? e.name),
          selected: _preview == e,
          onSelected: (_) => setState(() => _preview = e),
        ),
      FilterChip(
        avatar: const Icon(Icons.record_voice_over, size: 18),
        label: const Text('Konuşma'),
        selected: _talking,
        onSelected: (v) => setState(() => _talking = v),
      ),
      FilterChip(
        avatar: const Icon(Icons.celebration, size: 18),
        label: const Text('Özel gün'),
        selected: _party,
        onSelected: (v) => setState(() => _party = v),
      ),
    ]);
  }

  Future<void> _pickImage() async {
    final picked = await pickFileBytes(type: FileType.image);
    if (picked == null || !mounted) return;
    final profiles = context.read<ProfileService>();
    await profiles.setBackgroundImage(picked.bytes, picked.name);
    _set(() {
      _f.bgImage = profiles.profile.face.bgImage;
      _f.bgStyle = 'image';
    });
  }

  List<Widget> _controls(String mode) {
    final f = _f;
    return [
      SectionCard(
        title: 'Görünüm',
        icon: Icons.face_retouching_natural,
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'face', label: Text('Robot yüzü'), icon: Icon(Icons.tablet_android)),
              ButtonSegment(value: 'mascot', label: Text('Eski maskotlar'), icon: Icon(Icons.pets)),
            ],
            selected: {mode},
            onSelectionChanged: (s) => context.read<ProfileService>().update((p) => p.displayMode = s.first),
          ),
          const SizedBox(height: 8),
          const Text('Hazır temalar:', style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in FaceConfig.presets().entries)
              ActionChip(label: Text(e.key), onPressed: () => _set(() => _f = e.value)),
          ]),
        ],
      ),
      SectionCard(title: 'Arka plan', icon: Icons.gradient, children: [
        DropdownButtonFormField<String>(
          value: f.bgStyle,
          decoration: const InputDecoration(labelText: 'Arka plan türü'),
          items: [
            for (final e in FaceConfig.bgStyleLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => _set(() => f.bgStyle = v ?? f.bgStyle),
        ),
        if (f.bgStyle != 'solid')
          ColorRow(label: f.bgStyle == 'radial' ? 'Orta renk' : 'Üst renk', color: f.bgTop, onChanged: (c) => _set(() => f.bgTop = c)),
        ColorRow(
            label: f.bgStyle == 'solid' ? 'Renk' : (f.bgStyle == 'radial' ? 'Kenar renk' : 'Alt renk'),
            color: f.bgBottom,
            onChanged: (c) => _set(() => f.bgBottom = c)),
        if (f.bgStyle == 'image') ...[
          Row(children: [
            Expanded(child: Text(f.bgImage.isEmpty ? 'Resim seçilmedi' : 'Resim yüklü', style: const TextStyle(color: Colors.black54))),
            OutlinedButton.icon(onPressed: _pickImage, icon: const Icon(Icons.image), label: const Text('Resim seç')),
          ]),
          LabeledSlider(
            label: 'Karartma',
            value: f.bgImageDim,
            min: 0,
            max: 0.9,
            format: (v) => '%${(v * 100).round()}',
            onChanged: (v) => _set(() => f.bgImageDim = v),
          ),
          const Text('Resim profil yedeğine (.zip) eklenir. Yüzün okunması için biraz karartma iyi olur.',
              style: TextStyle(fontSize: 12, color: Colors.black54)),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Kenarları hafif karart'),
          value: f.vignette,
          onChanged: (v) => _set(() => f.vignette = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ekran çizgileri (LED ekran etkisi)'),
          value: f.scanlines,
          onChanged: (v) => _set(() => f.scanlines = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Müzik çalarken renkli ışıklar'),
          value: f.musicParty,
          onChanged: (v) => _set(() => f.musicParty = v),
        ),
      ]),
      SectionCard(title: 'Hareketli süsler', icon: Icons.auto_awesome, children: [
        DropdownButtonFormField<String>(
          value: f.particles,
          decoration: const InputDecoration(labelText: 'Arka planda'),
          items: [
            for (final e in FaceConfig.particleLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => _set(() => f.particles = v ?? f.particles),
        ),
        if (f.particles != 'none') ...[
          if (f.particles != 'confetti')
            ColorRow(label: 'Süs rengi', color: f.particleColor, allowAlpha: true, onChanged: (c) => _set(() => f.particleColor = c)),
          LabeledSlider(
              label: 'Miktar', value: f.particleAmount, min: 0.05, max: 1, format: (v) => '%${(v * 100).round()}', onChanged: (v) => _set(() => f.particleAmount = v)),
          LabeledSlider(
              label: 'Hız', value: f.particleSpeed, min: 0.2, max: 3, format: (v) => '${v.toStringAsFixed(1)}x', onChanged: (v) => _set(() => f.particleSpeed = v)),
        ],
        const Divider(),
        DropdownButtonFormField<String>(
          value: f.accessory,
          decoration: const InputDecoration(labelText: 'Aksesuar'),
          items: [
            for (final e in FaceConfig.accessoryLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => _set(() => f.accessory = v ?? f.accessory),
        ),
        if (f.accessory != 'none')
          ColorRow(label: 'Aksesuar rengi', color: f.accessoryColor, onChanged: (c) => _set(() => f.accessoryColor = c)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Özel günlerde ve doğum günlerinde parti şapkası ve konfeti'),
          value: f.specialDayParty,
          onChanged: (v) => _set(() => f.specialDayParty = v),
        ),
      ]),
      SectionCard(
        title: 'Yerleşim ve çerçeve',
        subtitle: 'Yüzü robot gövdesindeki ekran boşluğuna oturtmak için.',
        icon: Icons.open_with,
        children: [
          LabeledSlider(
              label: 'Yüz boyu', value: f.faceScale, min: 0.5, max: 1.6, format: (v) => '%${(v * 100).round()}', onChanged: (v) => _set(() => f.faceScale = v)),
          LabeledSlider(
              label: 'Sağa / sola', value: f.faceOffsetX, min: -0.4, max: 0.4, format: (v) => (v * 100).round().toString(), onChanged: (v) => _set(() => f.faceOffsetX = v)),
          LabeledSlider(
              label: 'Yukarı / aşağı', value: f.faceOffsetY, min: -0.4, max: 0.4, format: (v) => (v * 100).round().toString(), onChanged: (v) => _set(() => f.faceOffsetY = v)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _set(() {
                f.faceScale = 1;
                f.faceOffsetX = 0;
                f.faceOffsetY = 0;
              }),
              child: const Text('Ortala'),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Yüzü ters çevir (tablet baş aşağı takıldıysa)'),
            value: f.flip,
            onChanged: (v) => _set(() => f.flip = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Ekran kenarında çerçeve'),
            value: f.frame,
            onChanged: (v) => _set(() => f.frame = v),
          ),
          if (f.frame) ...[
            ColorRow(label: 'Çerçeve rengi', color: f.frameColor, onChanged: (c) => _set(() => f.frameColor = c)),
            LabeledSlider(label: 'Kalınlık', value: f.frameWidth, min: 0.005, max: 0.1, onChanged: (v) => _set(() => f.frameWidth = v)),
            LabeledSlider(label: 'Köşe yuvarlaklığı', value: f.frameRadius, min: 0, max: 0.3, onChanged: (v) => _set(() => f.frameRadius = v)),
          ],
        ],
      ),
      SectionCard(
        title: 'Gece görünümü',
        subtitle: 'Belirlenen saatlerde renkler kısılır; parlak ekran göz yormaz.',
        icon: Icons.nightlight_round,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Gece görünümünü kullan'),
            value: f.autoNight,
            onChanged: (v) => _set(() => f.autoNight = v),
          ),
          if (f.autoNight) ...[
            Row(children: [
              const Text('Başlangıç'),
              TextButton(
                onPressed: () async {
                  final t = await pickTime(context, f.nightStart);
                  if (t != null) _set(() => f.nightStart = t);
                },
                child: Text(f.nightStart, style: const TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 16),
              const Text('Bitiş'),
              TextButton(
                onPressed: () async {
                  final t = await pickTime(context, f.nightEnd);
                  if (t != null) _set(() => f.nightEnd = t);
                },
                child: Text(f.nightEnd, style: const TextStyle(fontSize: 18)),
              ),
            ]),
            ColorRow(label: 'Gece üst renk', color: f.nightBgTop, onChanged: (c) => _set(() => f.nightBgTop = c)),
            ColorRow(label: 'Gece alt renk', color: f.nightBgBottom, onChanged: (c) => _set(() => f.nightBgBottom = c)),
            ColorRow(label: 'Gece göz rengi', color: f.nightEyeColor, onChanged: (c) => _set(() => f.nightEyeColor = c)),
            OutlinedButton(
              onPressed: () {
                setState(() => _nightPreview = true);
                Future.delayed(const Duration(seconds: 3), () {
                  if (mounted) setState(() => _nightPreview = false);
                });
              },
              child: const Text('3 saniye gece görünümünü göster'),
            ),
          ],
        ],
      ),
      SectionCard(title: 'Gözler', icon: Icons.remove_red_eye, children: [
        DropdownButtonFormField<String>(
          value: f.eyeShape,
          decoration: const InputDecoration(labelText: 'Göz şekli'),
          items: [
            for (final e in FaceConfig.eyeShapeLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => _set(() => f.eyeShape = v ?? f.eyeShape),
        ),
        ColorRow(label: 'Göz rengi', color: f.eyeColor, onChanged: (c) => _set(() => f.eyeColor = c)),
        LabeledSlider(label: 'Genişlik', value: f.eyeWidth, min: 0.04, max: 0.3, onChanged: (v) => _set(() => f.eyeWidth = v)),
        LabeledSlider(label: 'Yükseklik', value: f.eyeHeight, min: 0.08, max: 0.6, onChanged: (v) => _set(() => f.eyeHeight = v)),
        LabeledSlider(label: 'Aralık', value: f.eyeSpacing, min: 0.15, max: 0.7, onChanged: (v) => _set(() => f.eyeSpacing = v)),
        LabeledSlider(label: 'Dikey konum', value: f.eyeY, min: 0.2, max: 0.6, onChanged: (v) => _set(() => f.eyeY = v)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Göz bebeği'),
          value: f.pupils,
          onChanged: (v) => _set(() => f.pupils = v),
        ),
        if (f.pupils) ...[
          ColorRow(label: 'Göz bebeği rengi', color: f.pupilColor, onChanged: (c) => _set(() => f.pupilColor = c)),
          LabeledSlider(label: 'Göz bebeği boyu', value: f.pupilSize, min: 0.2, max: 0.9, onChanged: (v) => _set(() => f.pupilSize = v)),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Parıltı noktaları'),
          value: f.highlights,
          onChanged: (v) => _set(() => f.highlights = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Işıma (glow)'),
          value: f.glow,
          onChanged: (v) => _set(() => f.glow = v),
        ),
        if (f.glow)
          LabeledSlider(label: 'Işıma gücü', value: f.glowStrength, min: 0, max: 1, onChanged: (v) => _set(() => f.glowStrength = v)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Göz çevresinde çizgi'),
          value: f.eyeOutline,
          onChanged: (v) => _set(() => f.eyeOutline = v),
        ),
        if (f.eyeOutline) ...[
          ColorRow(label: 'Çizgi rengi', color: f.eyeOutlineColor, onChanged: (c) => _set(() => f.eyeOutlineColor = c)),
          LabeledSlider(label: 'Çizgi kalınlığı', value: f.eyeOutlineWidth, min: 0.002, max: 0.03, onChanged: (v) => _set(() => f.eyeOutlineWidth = v)),
        ],
      ]),
      SectionCard(title: 'Duygular', icon: Icons.emoji_emotions, children: [
        LabeledSlider(
          label: 'İfade gücü',
          value: f.expressionStrength,
          min: 0.3,
          max: 1.6,
          format: (v) => '%${(v * 100).round()}',
          onChanged: (v) => _set(() => f.expressionStrength = v),
        ),
        const Text('Düşük: sakin ve hafif ifadeler. Yüksek: abartılı, çizgi film gibi ifadeler.',
            style: TextStyle(fontSize: 12, color: Colors.black54)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Duyguya göre göz rengi değişsin'),
          subtitle: const Text('Ağız ve kaş göz ile aynı renkteyse onlar da değişir.'),
          value: f.emotionColors,
          onChanged: (v) => _set(() => f.emotionColors = v),
        ),
        if (f.emotionColors)
          for (final e in FaceConfig.defaultEmotionEyeColors.keys)
            ColorRow(
              label: emotionLabels[emotionFromName(e)] ?? e,
              color: f.emotionEyeColors[e] ?? f.eyeColor,
              onChanged: (c) => _set(() => f.emotionEyeColors[e] = c),
            ),
      ]),
      SectionCard(title: 'Kaşlar ve yanaklar', icon: Icons.mood, children: [
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Kaşlar'), value: f.brows, onChanged: (v) => _set(() => f.brows = v)),
        if (f.brows) ...[
          ColorRow(label: 'Kaş rengi', color: f.browColor, onChanged: (c) => _set(() => f.browColor = c)),
          LabeledSlider(label: 'Kaş kalınlığı', value: f.browThickness, min: 0.008, max: 0.06, onChanged: (v) => _set(() => f.browThickness = v)),
        ],
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Yanak pembeliği'), value: f.cheeks, onChanged: (v) => _set(() => f.cheeks = v)),
        if (f.cheeks)
          ColorRow(label: 'Yanak rengi', color: f.cheekColor, allowAlpha: true, onChanged: (c) => _set(() => f.cheekColor = c)),
      ]),
      SectionCard(title: 'Ağız', icon: Icons.sentiment_satisfied_alt, children: [
        DropdownButtonFormField<String>(
          value: f.mouthStyle,
          decoration: const InputDecoration(labelText: 'Ağız tipi'),
          items: [
            for (final e in FaceConfig.mouthStyleLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => _set(() => f.mouthStyle = v ?? f.mouthStyle),
        ),
        ColorRow(label: 'Ağız rengi', color: f.mouthColor, onChanged: (c) => _set(() => f.mouthColor = c)),
        LabeledSlider(label: 'Genişlik', value: f.mouthWidth, min: 0.06, max: 0.5, onChanged: (v) => _set(() => f.mouthWidth = v)),
        LabeledSlider(label: 'Dikey konum', value: f.mouthY, min: 0.55, max: 0.92, onChanged: (v) => _set(() => f.mouthY = v)),
        LabeledSlider(label: 'Çizgi kalınlığı', value: f.mouthThickness, min: 0.008, max: 0.07, onChanged: (v) => _set(() => f.mouthThickness = v)),
        LabeledSlider(
          label: 'Yatay kaydırma',
          value: f.mouthOffsetX,
          min: -0.25,
          max: 0.25,
          format: (v) => v.abs() < 0.005 ? 'ortada' : (v < 0 ? 'sola ${(v.abs() * 100).round()}' : 'sağa ${(v * 100).round()}'),
          onChanged: (v) => _set(() => f.mouthOffsetX = v),
        ),
        LabeledSlider(
          label: 'Gülümseme',
          value: f.mouthSmile,
          min: 0,
          max: 2,
          format: (v) => v < 0.15 ? 'düz' : (v < 0.8 ? 'hafif' : (v < 1.3 ? 'normal' : 'kocaman')),
          onChanged: (v) => _set(() => f.mouthSmile = v),
        ),
        LabeledSlider(
          label: 'Konuşurken açılma',
          value: f.mouthTalk,
          min: 0.2,
          max: 1.5,
          format: (v) => '%${(v * 100).round()}',
          onChanged: (v) => _set(() => f.mouthTalk = v),
        ),
        LabeledSlider(
          label: 'Dururken aralık',
          value: f.mouthRestOpen,
          min: 0,
          max: 0.6,
          format: (v) => v < 0.01 ? 'kapalı' : '%${(v * 100).round()}',
          onChanged: (v) => _set(() => f.mouthRestOpen = v),
        ),
        LabeledSlider(
          label: 'Açık ağız derinliği',
          value: f.mouthDepth,
          min: 0.5,
          max: 2,
          format: (v) => '×${v.toStringAsFixed(1)}',
          onChanged: (v) => _set(() => f.mouthDepth = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ağız içi rengi otomatik'),
          subtitle: const Text('Arka plana göre koyu ton seçilir'),
          value: f.mouthAutoInner,
          onChanged: (v) => _set(() => f.mouthAutoInner = v),
        ),
        if (!f.mouthAutoInner)
          ColorRow(label: 'Ağız içi rengi', color: f.mouthInnerColor, onChanged: (c) => _set(() => f.mouthInnerColor = c)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Açık ağızda dil'), value: f.mouthTongue, onChanged: (v) => _set(() => f.mouthTongue = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Ağız parlasın'), value: f.mouthGlow, onChanged: (v) => _set(() => f.mouthGlow = v)),
        const Text('İpucu: Üstteki "Konuşma" düğmesiyle ağzın konuşurken nasıl göründüğünü deneyebilirsin.', style: TextStyle(fontSize: 12)),
      ]),
      SectionCard(title: 'Canlılık', icon: Icons.animation, children: [
        LabeledSlider(
          label: 'En kısa göz kırpma',
          value: f.blinkMinSec,
          min: 1,
          max: 10,
          format: (v) => '${v.toStringAsFixed(1)} sn',
          onChanged: (v) => _set(() {
            f.blinkMinSec = v;
            if (f.blinkMaxSec < v) f.blinkMaxSec = v;
          }),
        ),
        LabeledSlider(
          label: 'En uzun göz kırpma',
          value: f.blinkMaxSec,
          min: 1,
          max: 15,
          format: (v) => '${v.toStringAsFixed(1)} sn',
          onChanged: (v) => _set(() {
            f.blinkMaxSec = v;
            if (f.blinkMinSec > v) f.blinkMinSec = v;
          }),
        ),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Etrafa bakınsın'), value: f.lookAround, onChanged: (v) => _set(() => f.lookAround = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Nefes alır gibi hafif hareket'), value: f.breathe, onChanged: (v) => _set(() => f.breathe = v)),
        LabeledSlider(label: 'Animasyon hızı', value: f.animSpeed, min: 0.3, max: 2, format: (v) => '${v.toStringAsFixed(1)}x', onChanged: (v) => _set(() => f.animSpeed = v)),
      ]),
      const SizedBox(height: 8),
      FilledButton.icon(onPressed: _dirty ? _save : null, icon: const Icon(Icons.save), label: const Text('Kaydet')),
      const SizedBox(height: 40),
    ];
  }
}
