import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/chat_service.dart';
import '../../../services/profile_service.dart';
import 'common.dart';

/// Doğum günü listesi: robot o gün selamlarken ya da belirlenen saatte kutlar.
class BirthdaysScreen extends StatelessWidget {
  const BirthdaysScreen({super.key});

  static const _months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];

  static String describe(String date) {
    final m = RegExp(r'^\s*(?:\d{4}-)?(\d{1,2})-(\d{1,2})\s*$').firstMatch(date);
    if (m == null) return 'tarih hatalı';
    final mo = int.parse(m.group(1)!), d = int.parse(m.group(2)!);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return 'tarih hatalı';
    return '$d ${_months[mo - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    final today = p.birthdaysOn(DateTime.now());
    final sorted = [...p.birthdays]..sort((a, b) => a.date.compareTo(b.date));

    return AdminPage(
      title: 'Doğum Günleri',
      floating: FloatingActionButton.extended(
        onPressed: () => _edit(context, Birthday(), isNew: true),
        icon: const Icon(Icons.add),
        label: const Text('Doğum günü ekle'),
      ),
      children: [
        SectionCard(
          title: 'Kutlama',
          subtitle: '{isim} yerine o günün doğum günü olanların adı gelir. Aynı gün birden fazla kişi varsa hepsi birlikte söylenir.',
          icon: Icons.cake,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Doğum günlerini kutla'),
              value: p.featureSetting('birthdays'),
              onChanged: (v) => profiles.update((pp) => pp.features['birthdays'] = v),
            ),
            TextFormField(
              key: ValueKey('bdt-${p.birthdayText.hashCode}'),
              initialValue: p.birthdayText,
              decoration: const InputDecoration(labelText: 'Kutlama cümlesi'),
              maxLines: 2,
              onChanged: (v) {
                p.birthdayText = v;
                profiles.touch();
              },
            ),
            const SizedBox(height: 8),
            Row(children: [
              const Expanded(child: Text('Ne zaman söylesin?')),
              TextButton(
                onPressed: () async {
                  final t = await pickTime(context, p.birthdayTime.isEmpty ? '09:00' : p.birthdayTime);
                  if (t != null) profiles.update((pp) => pp.birthdayTime = t);
                },
                child: Text(p.birthdayTime.isEmpty ? 'İlk selamda' : 'Saat ${p.birthdayTime}'),
              ),
              if (p.birthdayTime.isNotEmpty)
                IconButton(
                  tooltip: 'Saati kaldır (ilk selamda söylesin)',
                  onPressed: () => profiles.update((pp) => pp.birthdayTime = ''),
                  icon: const Icon(Icons.close),
                ),
            ]),
            Text(
              today.isEmpty ? 'Bugün doğum günü olan yok.' : 'Bugün: ${today.map((b) => b.name).join(', ')}',
              style: const TextStyle(color: Colors.black54),
            ),
            if (today.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => context.read<ChatService>().say(p.birthdayMessage(DateTime.now())),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Şimdi söylet'),
                ),
              ),
          ],
        ),
        SectionCard(
          title: 'Liste (${p.birthdays.length})',
          subtitle: 'Okulda yalnız adı ve günü yazın; soyadı veya doğum yılı gerekmez.',
          icon: Icons.list,
          children: [
            if (sorted.isEmpty) const Text('Henüz kimse eklenmedi.', style: TextStyle(color: Colors.black54)),
            for (final b in sorted)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.cake, color: b.enabled ? Colors.pink : Colors.grey),
                title: Text(b.name.isEmpty ? '(adsız)' : b.name),
                subtitle: Text(describe(b.date)),
                trailing: Switch(
                  value: b.enabled,
                  onChanged: (v) {
                    b.enabled = v;
                    profiles.touch();
                  },
                ),
                onTap: () => _edit(context, b),
              ),
          ],
        ),
      ],
    );
  }

  static Future<void> _edit(BuildContext context, Birthday b, {bool isNew = false}) async {
    final profiles = context.read<ProfileService>();
    final name = TextEditingController(text: b.name);
    int month = 1, day = 1;
    final m = RegExp(r'^\s*(?:\d{4}-)?(\d{1,2})-(\d{1,2})\s*$').firstMatch(b.date);
    if (m != null) {
      month = int.parse(m.group(1)!).clamp(1, 12);
      day = int.parse(m.group(2)!).clamp(1, 31);
    }
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(isNew ? 'Doğum günü ekle' : 'Doğum günü'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: isNew, decoration: const InputDecoration(labelText: 'Ad (ör. Ayşe)')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: day,
                  decoration: const InputDecoration(labelText: 'Gün'),
                  items: [for (var i = 1; i <= 31; i++) DropdownMenuItem(value: i, child: Text('$i'))],
                  onChanged: (v) => setS(() => day = v ?? day),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  value: month,
                  decoration: const InputDecoration(labelText: 'Ay'),
                  items: [for (var i = 1; i <= 12; i++) DropdownMenuItem(value: i, child: Text(_months[i - 1]))],
                  onChanged: (v) => setS(() => month = v ?? month),
                ),
              ),
            ]),
          ]),
          actions: [
            if (!isNew)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                child: const Text('Sil', style: TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Kaydet')),
          ],
        ),
      ),
    );
    if (result == 'delete') {
      await profiles.update((pp) => pp.birthdays.removeWhere((x) => x.id == b.id));
    } else if (result == 'save') {
      final n = name.text.trim();
      if (n.isEmpty) return;
      final date = '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      await profiles.update((pp) {
        b.name = n;
        b.date = date;
        if (isNew) pp.birthdays.add(b);
      });
    }
    name.dispose();
  }
}
