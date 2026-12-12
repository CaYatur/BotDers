import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../services/profile_service.dart';
import '../../../services/schedule_link.dart';
import '../../../services/storage_service.dart';
import 'common.dart';

/// Ders programındaki ders saatlerinden otomatik anons üretme ayarları.
class ScheduleLinkScreen extends StatelessWidget {
  const ScheduleLinkScreen({super.key});

  static const _dayNames = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final storage = context.watch<StorageService>();
    final p = profiles.profile;
    final c = p.scheduleLink;
    final classes = storage.allClasses;
    final generated = buildScheduleAnnouncements(p, storage.allSchedules);
    final byDay = <int, List<String>>{};
    for (final a in generated) {
      for (final d in a.days) {
        byDay.putIfAbsent(d, () => []).add('${a.time} ${a.id.startsWith('auto_b') ? 'teneffüs' : 'ders çağrısı'}');
      }
    }

    return AdminPage(
      title: 'Ders Saatlerinden Anons',
      children: [
        SectionCard(
          title: 'Otomatik anons',
          icon: Icons.campaign,
          subtitle: 'Açıkken robot, ders programındaki ders başlangıçlarından önce kendiliğinden çağrı yapar. '
              'Elle girilen duyurular olduğu gibi kalır; ikisi birlikte çalışır.',
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ders saatlerinden otomatik anons'),
              value: p.featureSetting('scheduleAnnouncements'),
              onChanged: (v) => profiles.update((pp) => pp.features['scheduleAnnouncements'] = v),
            ),
            LabeledSlider(
              label: 'Dersten önce',
              value: c.minutesBefore.toDouble(),
              min: 0,
              max: 15,
              divisions: 15,
              format: (v) => v == 0 ? 'tam saatinde' : '${v.round()} dk',
              onChanged: (v) {
                c.minutesBefore = v.round();
                profiles.touch();
              },
            ),
            TextFormField(
              initialValue: c.lessonText,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Ders çağrısı',
                helperText: '{ders} dersin adı, {baslangic} başlama saati. Aynı anda birden çok ders başlıyorsa {ders} "ders" olur.',
                helperMaxLines: 2,
              ),
              onChanged: (v) {
                c.lessonText = v;
                profiles.touch();
              },
            ),
            const SizedBox(height: 8),
            Row(children: [
              const Text('Tekrar sayısı'),
              const SizedBox(width: 12),
              DropdownButton<int>(
                value: c.repeat.clamp(1, 3),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1')),
                  DropdownMenuItem(value: 2, child: Text('2')),
                  DropdownMenuItem(value: 3, child: Text('3')),
                ],
                onChanged: (v) => profiles.update((_) => c.repeat = v ?? 1),
              ),
              const SizedBox(width: 24),
              const Text('Sonra çalınacak şarkı'),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: p.songById(c.songId) != null ? c.songId : '',
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Yok')),
                    for (final s in p.songs) DropdownMenuItem(value: s.id, child: Text(s.name)),
                  ],
                  onChanged: (v) => profiles.update((_) => c.songId = v ?? ''),
                ),
              ),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ders bitince teneffüs anonsu yap'),
              subtitle: const Text('Günün son dersinin bitişinde yapılmaz.'),
              value: c.announceBreak,
              onChanged: (v) => profiles.update((_) => c.announceBreak = v),
            ),
            if (c.announceBreak)
              TextFormField(
                initialValue: c.breakText,
                decoration: const InputDecoration(labelText: 'Teneffüs anonsu'),
                onChanged: (v) {
                  c.breakText = v;
                  profiles.touch();
                },
              ),
          ],
        ),
        SectionCard(
          title: 'Sınıflar',
          subtitle: 'Hiçbiri seçili değilse bütün sınıfların dersleri kullanılır.',
          icon: Icons.class_,
          children: [
            if (classes.isEmpty) const Text('Ders programında henüz sınıf yok.'),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final cl in classes)
                FilterChip(
                  label: Text(cl.name),
                  selected: c.classIds.contains(cl.id),
                  onSelected: (on) => profiles.update((_) {
                    if (on) {
                      c.classIds.add(cl.id);
                    } else {
                      c.classIds.remove(cl.id);
                    }
                  }),
                ),
            ]),
          ],
        ),
        SectionCard(
          title: 'Önizleme (${generated.length} anons)',
          icon: Icons.preview,
          children: [
            if (generated.isEmpty) const Text('Ders programında ders saati bulunamadı.'),
            for (int d = 1; d <= 7; d++)
              if (byDay[d] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('${_dayNames[d - 1]}: ${byDay[d]!.join(', ')}'),
                ),
            if (!p.feature('scheduleAnnouncements') && generated.isNotEmpty)
              const Text('Özellik kapalı olduğu için bu anonslar şu an yapılmıyor.', style: TextStyle(color: Colors.orange)),
          ],
        ),
      ],
    );
  }
}
