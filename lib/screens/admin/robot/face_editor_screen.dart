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
    final mode = context.watch<ProfileService>().profile.displayMode;
    final preview = AspectRatio(
      aspectRatio: 16 / 10,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: RobotFace(
          config: _f,
          emotion: _preview,
          listening: _preview == Emotion.listening,
          mouthLevel: _talkLevel,
          micLevel: () => 0.5,
        ),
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
    ]);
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
        ColorRow(label: 'Üst renk', color: f.bgTop, onChanged: (c) => _set(() => f.bgTop = c)),
        ColorRow(label: 'Alt renk', color: f.bgBottom, onChanged: (c) => _set(() => f.bgBottom = c)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ekran çizgileri (LED ekran etkisi)'),
          value: f.scanlines,
          onChanged: (v) => _set(() => f.scanlines = v),
        ),
      ]),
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
