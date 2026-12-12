import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../models/face_config.dart';
import '../../../services/ambient_service.dart';
import '../../../services/profile_service.dart';
import 'common.dart';

/// Dokunma, göz takibi, boşta mimikler, saat, altyazı, ekran panosu ve gürültü uyarısı.
class InteractionScreen extends StatelessWidget {
  const InteractionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    final it = p.interaction;
    final sc = p.screen;
    final nz = p.noise;

    Widget featureSwitch(String key, String title, {String? subtitle}) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          value: p.featureSetting(key),
          onChanged: (v) => profiles.update((pp) => pp.features[key] = v),
        );

    Widget actionDrop(String label, String value, ValueChanged<String> onChanged, {bool allowNone = true}) =>
        DropdownButtonFormField<String>(
          value: InteractionSettings.actionLabels.containsKey(value) ? value : 'none',
          decoration: InputDecoration(labelText: label),
          items: [
            for (final e in InteractionSettings.actionLabels.entries)
              if (allowNone || e.key != 'none') DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v == null) return;
            onChanged(v);
            profiles.touch();
          },
        );

    return AdminPage(
      title: 'Etkileşim ve Ekran',
      children: [
        SectionCard(
          title: 'Dokunma',
          subtitle: 'Robotun yüzüne dokunulunca ne yapacağını seçin.',
          icon: Icons.touch_app,
          children: [
            actionDrop('Tek dokunuş', it.tapAction, (v) => it.tapAction = v),
            const SizedBox(height: 8),
            actionDrop('Çift dokunuş', it.doubleTapAction, (v) => it.doubleTapAction = v),
            const Text('Çift dokunuş seçilirse tek dokunuş yarım saniye geç algılanır.',
                style: TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 8),
            actionDrop('Basılı tutma', it.longPressAction, (v) => it.longPressAction = v),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: emotionFromName(it.touchEmotion).name,
              decoration: const InputDecoration(labelText: 'Dokununca bir an gösterilecek ifade'),
              items: [
                for (final e in emotionLabels.entries) DropdownMenuItem(value: e.key.name, child: Text(e.value)),
              ],
              onChanged: (v) {
                it.touchEmotion = v ?? it.touchEmotion;
                profiles.touch();
              },
            ),
            const SizedBox(height: 8),
            LinesField(
              label: 'Dokunma tepkileri ("Dokunma tepkisi" seçildiğinde)',
              lines: p.conversation.touchReactions,
              minLines: 3,
              hint: 'Her satıra bir cümle. Rastgele biri söylenir.',
              onChanged: (l) {
                p.conversation.touchReactions = l;
                profiles.touch();
              },
            ),
          ],
        ),
        SectionCard(title: 'Bakış ve mimikler', icon: Icons.visibility, children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dokunulan yere baksın'),
            value: it.eyesFollowTouch,
            onChanged: (v) {
              it.eyesFollowTouch = v;
              profiles.touch();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Kamera açıkken önündeki kişiye baksın'),
            subtitle: const Text('Gelen-giden selamlamada ön kamera açıksa çalışır.'),
            value: it.eyesFollowFace,
            onChanged: (v) {
              it.eyesFollowFace = v;
              profiles.touch();
            },
          ),
          if (it.eyesFollowFace)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bakış yönünü ters çevir'),
              subtitle: const Text('Gözler kişinin tersine bakıyorsa açın.'),
              value: it.mirrorFaceGaze,
              onChanged: (v) {
                it.mirrorFaceGaze = v;
                profiles.touch();
              },
            ),
          featureSwitch('idleExpressions', 'Boştayken ara sıra mimik yapsın',
              subtitle: 'Göz kırpma, gülümseme, düşünme gibi küçük ifadeler.'),
          if (p.feature('idleExpressions'))
            LabeledSlider(
              label: 'Ortalama aralık',
              value: it.idleExpressionSeconds.toDouble().clamp(8, 120),
              min: 8,
              max: 120,
              divisions: 28,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                it.idleExpressionSeconds = v.round();
                profiles.touch();
              },
            ),
        ]),
        SectionCard(title: 'Saat', icon: Icons.schedule, children: [
          featureSwitch('clock', 'Ekranda saat göster'),
          if (p.feature('clock')) ...[
            DropdownButtonFormField<String>(
              value: sc.clockPosition,
              decoration: const InputDecoration(labelText: 'Yeri'),
              items: [
                for (final e in ScreenSettings.clockPositions.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) {
                sc.clockPosition = v ?? sc.clockPosition;
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'Büyüklük',
              value: sc.clockSize.clamp(16, 80),
              min: 16,
              max: 80,
              format: (v) => '${v.round()}',
              onChanged: (v) {
                sc.clockSize = v;
                profiles.touch();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tarihi ve günü de yaz'),
              value: sc.clockShowDate,
              onChanged: (v) {
                sc.clockShowDate = v;
                profiles.touch();
              },
            ),
          ],
        ]),
        SectionCard(title: 'Altyazı', icon: Icons.subtitles, children: [
          featureSwitch('subtitles', 'Robotun söylediğini ekrana yaz'),
          if (p.feature('subtitles')) ...[
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'bottom', label: Text('Altta')),
                ButtonSegment(value: 'top', label: Text('Üstte')),
              ],
              selected: {sc.subtitlePosition},
              onSelectionChanged: (v) {
                sc.subtitlePosition = v.first;
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'Yazı boyu',
              value: p.subtitleSize.toDouble(),
              min: 12,
              max: 60,
              divisions: 48,
              format: (v) => '${v.round()}',
              onChanged: (v) {
                p.subtitleSize = v.round();
                profiles.touch();
              },
            ),
            ColorRow(
              label: 'Yazı rengi',
              color: colorFromHex(sc.subtitleColor, Colors.white),
              onChanged: (c) {
                sc.subtitleColor = colorToHex(c);
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'Arka şerit koyuluğu',
              value: sc.subtitleBgOpacity,
              min: 0,
              max: 1,
              format: (v) => '%${(v * 100).round()}',
              onChanged: (v) {
                sc.subtitleBgOpacity = v;
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'Konuşma bitince ekranda kalma',
              value: sc.subtitleLingerSeconds,
              min: 0,
              max: 20,
              divisions: 20,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                sc.subtitleLingerSeconds = v.roundToDouble();
                profiles.touch();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Uzun cümleleri okuma süresi kadar göster'),
              subtitle: const Text('Altyazı, cümlenin uzunluğuna göre okunabilecek kadar ekranda kalır. '
                  'Yeni bir cümle gelince hemen yenisi yazılır.'),
              value: sc.subtitleReadTime,
              onChanged: (v) {
                sc.subtitleReadTime = v;
                profiles.touch();
              },
            ),
          ],
        ]),
        SectionCard(
          title: 'Ekran panosu',
          subtitle: 'Robot konuşmuyorken ekranın altında sırayla duyuru yazıları gösterir. '
              '{saat}, {gün} ve {tarih} yazabilirsiniz.',
          icon: Icons.campaign,
          children: [
            featureSwitch('noticeBoard', 'Ekran panosu açık'),
            LinesField(
              label: 'Pano yazıları',
              lines: sc.notices,
              minLines: 3,
              hint: 'Her satıra bir yazı. Örnek: Cuma günü veli toplantısı var.',
              onChanged: (l) {
                sc.notices = l;
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'Her yazı ekranda',
              value: sc.noticeSeconds.toDouble().clamp(3, 30),
              min: 3,
              max: 30,
              divisions: 27,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                sc.noticeSeconds = v.round();
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'Yazı boyu',
              value: sc.noticeSize.clamp(14, 48),
              min: 14,
              max: 48,
              format: (v) => '${v.round()}',
              onChanged: (v) {
                sc.noticeSize = v;
                profiles.touch();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Boştayken arada bir sesli de okusun'),
              subtitle: const Text('"Boşta konuşma" özelliği açıksa çalışır. "Duyurular ne" diye sorulunca da okur.'),
              value: sc.readNoticesAloud,
              onChanged: (v) {
                sc.readNoticesAloud = v;
                profiles.touch();
              },
            ),
          ],
        ),
        SectionCard(
          title: 'Gürültü uyarısı',
          subtitle: 'Sınıf uzun süre çok gürültülüyse robot nazikçe uyarır. '
              'Mikrofon yalnız dinlerken ölçer, bu yüzden "otomatik dinleme" açık olmalı. Ses kaydedilmez.',
          icon: Icons.volume_up,
          children: [
            featureSwitch('noiseWarning', 'Gürültü uyarısı açık'),
            const _NoiseLive(),
            LabeledSlider(
              label: 'Gürültü eşiği',
              value: nz.thresholdDb.clamp(-45, 0),
              min: -45,
              max: 0,
              divisions: 45,
              format: (v) => '${v.round()} dB',
              onChanged: (v) {
                nz.thresholdDb = v;
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'Kaç saniye sürerse uyarsın',
              value: nz.seconds.toDouble().clamp(2, 30),
              min: 2,
              max: 30,
              divisions: 28,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                nz.seconds = v.round();
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'İki uyarı arası en az',
              value: nz.cooldownSeconds.toDouble().clamp(30, 900),
              min: 30,
              max: 900,
              divisions: 29,
              format: (v) => '${(v / 60).toStringAsFixed(1)} dk',
              onChanged: (v) {
                nz.cooldownSeconds = v.round();
                profiles.touch();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ekranda ses seviyesi göstergesi'),
              value: nz.showMeter,
              onChanged: (v) {
                nz.showMeter = v;
                profiles.touch();
              },
            ),
            LinesField(
              label: 'Uyarı cümleleri',
              lines: nz.phrases,
              minLines: 3,
              hint: 'Her satıra bir cümle.',
              onChanged: (l) {
                nz.phrases = l;
                profiles.touch();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _NoiseLive extends StatelessWidget {
  const _NoiseLive();

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AmbientService>();
    final level = a.noiseLevel;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        const Text('Şu anki ses: '),
        Expanded(
          child: a.measuring
              ? LinearProgressIndicator(
                  value: level,
                  minHeight: 10,
                  color: level > 0.75 ? Colors.red : (level > 0.5 ? Colors.orange : Colors.green),
                )
              : const Text('ölçülmüyor (robot şu an dinlemiyor)', style: TextStyle(color: Colors.black54)),
        ),
      ]),
    );
  }
}
