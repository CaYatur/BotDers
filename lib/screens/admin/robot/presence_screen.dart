import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/presence_service.dart';
import '../../../services/profile_service.dart';
import '../../../services/remote_panel_service.dart';
import 'common.dart';

/// Gelen-giden selamlama: ön kamera ve isteğe bağlı hareket sensörleri.
class PresenceScreen extends StatelessWidget {
  const PresenceScreen({super.key});

  static const _modeNames = {'arrive': 'Hoş geldin', 'depart': 'Güle güle', 'generic': 'Merhaba'};

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final presence = context.watch<PresenceService>();
    final remote = context.watch<RemotePanelService>();
    final p = profiles.profile;
    final c = p.presence;
    final ctrl = presence.controller;

    final sensorUrl = remote.addresses.isEmpty
        ? null
        : '${remote.addresses.first}/api/presence?key=${remote.sensorKey}&sensor=a';

    return AdminPage(
      title: 'Gelen-Giden Selamlama',
      children: [
        SectionCard(
          title: 'Ön kamera',
          icon: Icons.photo_camera_front,
          subtitle: 'Robot ön kamerada yaklaşan bir yüz görünce selam verir. Görüntü yalnızca tablette, '
              'o anda incelenir: fotoğraf kaydedilmez, kimse tanınmaz, hiçbir yere gönderilmez.',
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Kamerayla selamla'),
              value: p.featureSetting('presenceCamera'),
              onChanged: (v) => profiles.update((pp) => pp.features['presenceCamera'] = v),
            ),
            Text('Durum: ${presence.status}'
                '${presence.faceVisible ? ' • ${presence.faceCount} yüz görülüyor' : ''}'),
            if (!PresenceService.cameraSupported)
              const Text('Bu cihazda kamera desteklenmiyor (yalnızca Android ve iOS).', style: TextStyle(color: Colors.orange)),
            if (ctrl != null && ctrl.value.isInitialized)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    height: 180,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: AspectRatio(aspectRatio: 1 / ctrl.value.aspectRatio, child: CameraPreview(ctrl)),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              value: const [-1, 0, 90, 180, 270].contains(c.cameraRotation) ? c.cameraRotation : -1,
              decoration: const InputDecoration(
                labelText: 'Görüntü yönü',
                helperText: 'Önünüzde durduğunuz halde yüz görülmüyorsa diğer açıları deneyin.',
              ),
              items: const [
                DropdownMenuItem(value: -1, child: Text('Otomatik')),
                DropdownMenuItem(value: 0, child: Text('0°')),
                DropdownMenuItem(value: 90, child: Text('90°')),
                DropdownMenuItem(value: 180, child: Text('180°')),
                DropdownMenuItem(value: 270, child: Text('270°')),
              ],
              onChanged: (v) => profiles.update((_) => c.cameraRotation = v ?? -1),
            ),
            const SizedBox(height: 8),
            LabeledSlider(
              label: 'Yakınlık',
              value: c.minFaceSize,
              min: 0.04,
              max: 0.4,
              divisions: 18,
              format: (v) => '%${(v * 100).round()}',
              onChanged: (v) {
                c.minFaceSize = v;
                profiles.touch();
              },
            ),
            const Text('Yüz, görüntü genişliğinin bu oranından küçükse (uzaktaysa) selam verilmez.',
                style: TextStyle(fontSize: 12, color: Colors.black54)),
            LabeledSlider(
              label: 'Yeni kişi sayılması',
              value: c.absenceSeconds.toDouble(),
              min: 2,
              max: 60,
              divisions: 29,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                c.absenceSeconds = v.round();
                profiles.touch();
              },
            ),
            const Text('Görüntüden bu kadar süre yüz kaybolursa, sonra gelen yüz yeni kişi sayılır.',
                style: TextStyle(fontSize: 12, color: Colors.black54)),
            LabeledSlider(
              label: 'Tarama aralığı',
              value: c.scanIntervalMs.toDouble(),
              min: 200,
              max: 2000,
              divisions: 18,
              format: (v) => '${(v / 1000).toStringAsFixed(1)} sn',
              onChanged: (v) {
                c.scanIntervalMs = v.round();
                profiles.touch();
              },
            ),
          ],
        ),
        SectionCard(
          title: 'Selam kuralları',
          icon: Icons.tune,
          children: [
            LabeledSlider(
              label: 'İki selam arası',
              value: c.cooldownSeconds.toDouble(),
              min: 3,
              max: 120,
              divisions: 39,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                c.cooldownSeconds = v.round();
                profiles.touch();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Konuşurken, oyun oynarken ya da müzik çalarken selam verme'),
              value: c.pauseWhileTalking,
              onChanged: (v) => profiles.update((_) => c.pauseWhileTalking = v),
            ),
            Text('Bugün verilen selam: ${presence.greetedToday}'
                '${presence.lastEvent.isEmpty ? '' : ' • Son: ${presence.lastEvent}'}'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in ['auto', 'arrive', 'depart', 'generic'])
                OutlinedButton(
                  onPressed: () async {
                    final ok = await presence.trigger(m, source: 'deneme');
                    if (!ok && context.mounted) {
                      showSnack(context, 'Şu an selam verilmedi (bekleme süresi, uyku ya da robot meşgul).');
                    }
                  },
                  child: Text(m == 'auto' ? 'Dene (saate göre)' : 'Dene: ${_modeNames[m]}'),
                ),
            ]),
          ],
        ),
        SectionCard(
          title: 'Saat aralıkları',
          subtitle: 'Hangi saatlerde "hoş geldin", hangi saatlerde "güle güle" denileceği. '
              'Hiçbir aralığa girmeyen saatlerde "merhaba" cümleleri kullanılır.',
          icon: Icons.schedule,
          children: [
            for (final w in c.windows)
              Row(children: [
                TextButton(
                  onPressed: () async {
                    final t = await pickTime(context, w.start);
                    if (t != null) profiles.update((_) => w.start = t);
                  },
                  child: Text(w.start, style: const TextStyle(fontSize: 18)),
                ),
                const Text('–'),
                TextButton(
                  onPressed: () async {
                    final t = await pickTime(context, w.end);
                    if (t != null) profiles.update((_) => w.end = t);
                  },
                  child: Text(w.end, style: const TextStyle(fontSize: 18)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButton<String>(
                    value: w.mode,
                    isExpanded: true,
                    items: [
                      for (final e in _modeNames.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) => profiles.update((_) => w.mode = v ?? 'generic'),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => profiles.update((_) => c.windows.remove(w)),
                ),
              ]),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => profiles.update((_) => c.windows.add(PresenceWindow(start: '12:00', end: '13:00', mode: 'generic'))),
                icon: const Icon(Icons.add),
                label: const Text('Aralık ekle'),
              ),
            ),
            Text('Şu an: ${_modeNames[c.modeAt(DateTime.now())]}'),
          ],
        ),
        SectionCard(
          title: 'Söylenecek cümleler',
          subtitle: 'Her satır bir cümle; robot rastgele birini seçer. {selam} {ad} {saat} {gün} kullanılabilir.',
          icon: Icons.record_voice_over,
          children: [
            LinesField(
              label: 'Gelenlere (hoş geldin)',
              lines: c.arrivePhrases,
              onChanged: (v) {
                c.arrivePhrases = v;
                profiles.touch();
              },
            ),
            LinesField(
              label: 'Gidenlere (güle güle)',
              lines: c.departPhrases,
              onChanged: (v) {
                c.departPhrases = v;
                profiles.touch();
              },
            ),
            LinesField(
              label: 'Diğer saatlerde (merhaba)',
              lines: c.genericPhrases,
              onChanged: (v) {
                c.genericPhrases = v;
                profiles.touch();
              },
            ),
          ],
        ),
        SectionCard(
          title: 'Hareket sensörü (isteğe bağlı)',
          icon: Icons.sensors,
          subtitle: 'Kapıya takılan bir ESP32 + PIR sensörü, aşağıdaki adrese istek göndererek selam verdirir. '
              'Örnek kod: docs/esp32_pir_sensor.ino. Uzaktan yönetim paneli açık olmalıdır.',
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sensörle selamla'),
              value: p.featureSetting('presenceSensor'),
              onChanged: (v) => profiles.update((pp) => pp.features['presenceSensor'] = v),
            ),
            DropdownButtonFormField<String>(
              value: c.sensorMode == 'direction' ? 'direction' : 'single',
              decoration: const InputDecoration(labelText: 'Sensör düzeni'),
              items: const [
                DropdownMenuItem(value: 'single', child: Text('Tek sensör (saate göre selam)')),
                DropdownMenuItem(value: 'direction', child: Text('İki sensör: A sonra B = gelen, B sonra A = giden')),
              ],
              onChanged: (v) => profiles.update((_) => c.sensorMode = v ?? 'single'),
            ),
            if (c.sensorMode == 'direction') ...[
              LabeledSlider(
                label: 'İki sensör arası',
                value: c.directionWindowMs.toDouble(),
                min: 1000,
                max: 10000,
                divisions: 18,
                format: (v) => '${(v / 1000).toStringAsFixed(1)} sn',
                onChanged: (v) {
                  c.directionWindowMs = v.round();
                  profiles.touch();
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Yönü ters çevir (sensörler ters takıldıysa)'),
                value: c.swapDirection,
                onChanged: (v) => profiles.update((_) => c.swapDirection = v),
              ),
            ],
            const SizedBox(height: 6),
            if (!remote.running)
              Text(
                remote.error.isNotEmpty ? remote.error : 'Sensör adresi henüz açılmadı. Sensör özelliğini açınca kendiliğinden açılır.',
                style: const TextStyle(color: Colors.orange),
              ),
            const Text('Sensör adresi:'),
            SelectableText(
              sensorUrl ?? '(Tablet bir Wi-Fi ağına bağlı değil) /api/presence?key=${remote.sensorKey}&sensor=a',
              style: const TextStyle(fontFamily: 'monospace', color: kAdminBlue),
            ),
            const Text('İkinci sensör için sonundaki "a" yerine "b" yazılır. Bu anahtar yalnızca selam verdirebilir.',
                style: TextStyle(fontSize: 12, color: Colors.black54)),
            Wrap(spacing: 8, children: [
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: sensorUrl ?? remote.sensorKey));
                  showSnack(context, 'Kopyalandı');
                },
                icon: const Icon(Icons.copy),
                label: const Text('Kopyala'),
              ),
              TextButton.icon(
                onPressed: () async {
                  if (await confirmDialog(context, 'Yeni anahtar', 'Eski anahtar çalışmaz; sensörün kodunu da güncellemeniz gerekir. Devam edilsin mi?')) {
                    await remote.regenerateSensorKey();
                  }
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Yeni anahtar üret'),
              ),
              TextButton(onPressed: () => presence.sensorEvent('a'), child: const Text('Dene: A')),
              TextButton(onPressed: () => presence.sensorEvent('b'), child: const Text('Dene: B')),
            ]),
          ],
        ),
      ],
    );
  }
}
