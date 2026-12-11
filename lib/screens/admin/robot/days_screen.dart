import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/chat_service.dart';
import '../../../services/profile_service.dart';
import 'common.dart';

/// Özel günler (23 Nisan, doğum günü, bayram...) ve tatil günleri.
class DaysScreen extends StatelessWidget {
  const DaysScreen({super.key});

  static const _months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];

  static String describe(SpecialDay d) {
    final full = parseDay(d.date);
    String when;
    if (full != null) {
      when = '${full.day} ${_months[full.month - 1]} ${full.year} (tek sefer)';
    } else {
      final m = RegExp(r'^(\d{1,2})-(\d{1,2})$').firstMatch(d.date);
      final mo = m == null ? 0 : int.parse(m.group(1)!);
      when = (m == null || mo < 1 || mo > 12) ? '${d.date} (tarih hatalı)' : '${int.parse(m.group(2)!)} ${_months[mo - 1]} (her yıl)';
    }
    return d.time.isEmpty ? '$when · selamlarken' : '$when · saat ${d.time}';
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    final today = p.specialDaysOn(DateTime.now());
    final sorted = [...p.specialDays]..sort((a, b) => a.date.compareTo(b.date));

    return AdminPage(
      title: 'Özel Günler ve Tatiller',
      floating: FloatingActionButton.extended(
        onPressed: () => _edit(context, SpecialDay(), isNew: true),
        icon: const Icon(Icons.add),
        label: const Text('Özel gün ekle'),
      ),
      children: [
        if (!p.feature('specialDays'))
          const Card(
            color: Color(0xFFFFF3E0),
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('"Özel günler ve tatiller" özelliği kapalı. Özellikler ekranından açabilirsiniz.'),
            ),
          ),
        SectionCard(
          title: 'Bugün',
          icon: Icons.today,
          children: [
            Text(p.isHoliday(DateTime.now()) ? 'Bugün tatil listesinde: duyuru yapılmaz.' : 'Bugün normal gün.'),
            if (today.isNotEmpty) Text('Bugünün mesajı: ${today.map((d) => d.message).join(' / ')}'),
          ],
        ),
        SectionCard(
          title: 'Özel günler (${p.specialDays.length})',
          subtitle: 'Saat boşsa mesajı o gün selam verirken söyler ("bugün ne günü" diye sorulunca da). '
              'Saat yazılırsa o saatte duyuru gibi söyler. Tarih "04-23" ise her yıl, "2026-05-19" ise sadece o gün.',
          icon: Icons.celebration,
          children: [
            for (final d in sorted)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event, color: d.enabled ? kAdminBlue : Colors.black26),
                title: Text(d.message, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(describe(d)),
                trailing: Switch(
                  value: d.enabled,
                  onChanged: (v) {
                    d.enabled = v;
                    profiles.touch();
                  },
                ),
                onTap: () => _edit(context, d),
              ),
            if (sorted.isEmpty) const Text('Henüz özel gün yok.'),
          ],
        ),
        SectionCard(
          title: 'Tatil günleri',
          subtitle: 'Bu günlerde zamanlı duyurular yapılmaz. Tek gün için "2026-01-01", aralık için "2026-01-19..2026-01-30" yazın.',
          icon: Icons.beach_access,
          children: [
            LinesField(
              label: 'Tatiller',
              lines: p.holidays,
              hint: 'Her satıra bir tarih veya aralık (yıl-ay-gün).',
              onChanged: (l) {
                p.holidays = l;
                profiles.touch();
              },
            ),
            Builder(builder: (_) {
              final bad = p.holidays.where((h) => h.split('..').any((x) => parseDay(x) == null)).toList();
              return bad.isEmpty
                  ? const SizedBox.shrink()
                  : Text('Anlaşılamayan satırlar: ${bad.join(', ')}', style: const TextStyle(color: Colors.red));
            }),
          ],
        ),
        const SizedBox(height: 70),
      ],
    );
  }

  Future<void> _edit(BuildContext context, SpecialDay original, {bool isNew = false}) async {
    final d = SpecialDay.fromJson(original.toJson());
    final date = TextEditingController(text: d.date);
    final message = TextEditingController(text: d.message);
    var time = d.time;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(isNew ? 'Yeni özel gün' : 'Özel günü düzenle'),
          content: SizedBox(
            width: 480,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: date,
                decoration: const InputDecoration(
                  labelText: 'Tarih',
                  helperText: 'Her yıl: ay-gün (04-23)   Tek sefer: yıl-ay-gün (2026-05-19)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: message,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Mesaj', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text(time.isEmpty ? 'Saat: yok (selamlarken söyler)' : 'Saat: $time')),
                TextButton(
                  onPressed: () async {
                    final t = await pickTime(ctx, time.isEmpty ? '09:00' : time);
                    if (t != null) setLocal(() => time = t);
                  },
                  child: const Text('Saat seç'),
                ),
                if (time.isNotEmpty) TextButton(onPressed: () => setLocal(() => time = ''), child: const Text('Saati kaldır')),
              ]),
            ]),
          ),
          actions: [
            if (!isNew)
              TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Sil', style: TextStyle(color: Colors.red))),
            TextButton(onPressed: () => Navigator.pop(ctx, 'test'), child: const Text('Dinle')),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Kaydet')),
          ],
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    if (result == 'test') {
      context.read<ChatService>().say(message.text);
      return;
    }
    d
      ..date = date.text.trim()
      ..message = message.text.trim()
      ..time = time;
    if (result == 'save') {
      final ok = parseDay(d.date) != null || RegExp(r'^\d{1,2}-\d{1,2}$').hasMatch(d.date);
      if (!ok || d.message.isEmpty) {
        showSnack(context, 'Tarih "04-23" veya "2026-05-19" biçiminde olmalı, mesaj boş olmamalı', error: true);
        return;
      }
    }
    await context.read<ProfileService>().update((pp) {
      final i = pp.specialDays.indexWhere((x) => x.id == original.id);
      if (result == 'delete') {
        if (i >= 0) pp.specialDays.removeAt(i);
      } else if (i >= 0) {
        pp.specialDays[i] = d;
      } else {
        pp.specialDays.add(d);
      }
    });
  }
}
