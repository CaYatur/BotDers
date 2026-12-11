import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/profile_service.dart';
import '../../../services/scheduler_service.dart';
import 'common.dart';

/// Zamanlı duyurular: ders saati çağrısı, okul şarkısı vb.
class AnnouncementsScreen extends StatelessWidget {
  const AnnouncementsScreen({super.key});

  static const typeLabels = {
    'speak': 'Konuşma',
    'music': 'Şarkı',
    'both': 'Konuşma + şarkı',
  };

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    final list = [...p.announcements]..sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay));
    final enabled = p.feature('announcements');

    return AdminPage(
      title: 'Zamanlı Duyurular',
      floating: FloatingActionButton.extended(
        onPressed: () => _edit(context, Announcement(label: 'Yeni duyuru'), isNew: true),
        icon: const Icon(Icons.add),
        label: const Text('Duyuru ekle'),
      ),
      actions: [
        IconButton(
          tooltip: 'Birden çok saate aynı duyuruyu ekle',
          icon: const Icon(Icons.playlist_add),
          onPressed: () => _bulkAdd(context),
        ),
      ],
      children: [
        if (!enabled)
          Card(
            color: Colors.orange.shade50,
            child: ListTile(
              leading: const Icon(Icons.warning_amber, color: Colors.orange),
              title: const Text('Zamanlı duyurular kapalı'),
              subtitle: const Text('Duyuruların çalması için özelliği açın.'),
              trailing: TextButton(
                onPressed: () => profiles.update((pp) => pp.features['announcements'] = true),
                child: const Text('Aç'),
              ),
            ),
          ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(30),
            child: Text('Henüz duyuru yok. Sağ alttaki düğmeyle ekleyin.', textAlign: TextAlign.center),
          ),
        for (final a in list)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              onTap: () => _edit(context, a),
              leading: CircleAvatar(
                backgroundColor: a.enabled ? kAdminBlue : Colors.grey,
                foregroundColor: Colors.white,
                child: Icon(a.type == 'speak' ? Icons.campaign : (a.type == 'music' ? Icons.music_note : Icons.queue_music)),
              ),
              title: Text('${a.time}  ·  ${a.label.isEmpty ? typeLabels[a.type] : a.label}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: a.enabled ? null : Colors.grey)),
              subtitle: Text(
                '${ProfileService.daysLabel(a.days)} · ${typeLabels[a.type]}'
                '${a.type != 'music' && a.repeat > 1 ? ' · ${a.repeat} kez' : ''}'
                '${a.text.isNotEmpty && a.type != 'music' ? '\n${a.text}' : ''}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              isThreeLine: a.text.isNotEmpty && a.type != 'music',
              trailing: Switch(
                value: a.enabled,
                onChanged: (v) {
                  a.enabled = v;
                  profiles.save();
                },
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, Announcement original, {bool isNew = false}) async {
    final result = await Navigator.push<_EditResult>(
      context,
      MaterialPageRoute(builder: (_) => _AnnouncementEditor(item: Announcement.fromJson(original.toJson()), isNew: isNew)),
    );
    if (result == null || !context.mounted) return;
    final profiles = context.read<ProfileService>();
    await profiles.update((p) {
      p.announcements.removeWhere((x) => x.id == original.id);
      if (!result.delete) p.announcements.add(result.item);
    });
  }

  Future<void> _bulkAdd(BuildContext context) async {
    final timesCtrl = TextEditingController(text: '09:55, 10:55, 11:55');
    final textCtrl = TextEditingController();
    final labelCtrl = TextEditingController(text: 'Ders zamanı');
    List<int> days = [1, 2, 3, 4, 5];
    int repeat = 2;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Birden çok saate ekle'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Ad')),
                TextField(
                  controller: timesCtrl,
                  decoration: const InputDecoration(labelText: 'Saatler', helperText: 'Virgülle ayırın: 09:55, 10:55, 11:55'),
                ),
                TextField(
                  controller: textCtrl,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'Söylenecek metin'),
                ),
                const SizedBox(height: 10),
                DaysPicker(days: days, onChanged: (d) => setS(() => days = d)),
                LabeledSlider(
                  label: 'Tekrar',
                  value: repeat.toDouble(),
                  min: 1,
                  max: 5,
                  divisions: 4,
                  format: (v) => '${v.round()} kez',
                  onChanged: (v) => setS(() => repeat = v.round()),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final times = timesCtrl.text
        .split(RegExp(r'[,;\s–-]+'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .map(normalizeTime)
        .toSet()
        .toList();
    if (times.isEmpty || textCtrl.text.trim().isEmpty) {
      showSnack(context, 'Saat ve metin gerekli', error: true);
      return;
    }
    await context.read<ProfileService>().update((p) {
      for (final t in times) {
        p.announcements.add(Announcement(
          label: labelCtrl.text.trim(),
          time: t,
          days: days,
          text: textCtrl.text.trim(),
          repeat: repeat,
        ));
      }
    });
    if (context.mounted) showSnack(context, '${times.length} duyuru eklendi');
  }
}

class _EditResult {
  final Announcement item;
  final bool delete;
  _EditResult(this.item, {this.delete = false});
}

class _AnnouncementEditor extends StatefulWidget {
  final Announcement item;
  final bool isNew;
  const _AnnouncementEditor({required this.item, required this.isNew});

  @override
  State<_AnnouncementEditor> createState() => _AnnouncementEditorState();
}

class _AnnouncementEditorState extends State<_AnnouncementEditor> {
  Announcement get a => widget.item;
  late final _label = TextEditingController(text: a.label);
  late final _text = TextEditingController(text: a.text);

  @override
  void dispose() {
    _label.dispose();
    _text.dispose();
    super.dispose();
  }

  void _done() {
    a.label = _label.text.trim();
    a.text = _text.text.trim();
    if (a.type != 'music' && a.text.isEmpty) {
      showSnack(context, 'Söylenecek metni yazın', error: true);
      return;
    }
    if (a.days.isEmpty) {
      showSnack(context, 'En az bir gün seçin', error: true);
      return;
    }
    Navigator.pop(context, _EditResult(a));
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final songs = profiles.profile.songs;
    return AdminPage(
      title: widget.isNew ? 'Yeni duyuru' : 'Duyuruyu düzenle',
      actions: [
        if (!widget.isNew)
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Sil',
            onPressed: () async {
              final nav = Navigator.of(context);
              if (await confirmDialog(context, 'Silinsin mi?', 'Bu duyuru silinecek.', ok: 'Sil')) {
                nav.pop(_EditResult(a, delete: true));
              }
            },
          ),
        IconButton(icon: const Icon(Icons.check), tooltip: 'Tamam', onPressed: _done),
      ],
      children: [
        SectionCard(title: 'Ne zaman?', icon: Icons.schedule, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Saat'),
            trailing: OutlinedButton(
              onPressed: () async {
                final t = await pickTime(context, a.time);
                if (t != null) setState(() => a.time = t);
              },
              child: Text(a.time, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 6),
          DaysPicker(days: a.days, onChanged: (d) => setState(() => a.days = d)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Açık'),
            value: a.enabled,
            onChanged: (v) => setState(() => a.enabled = v),
          ),
        ]),
        SectionCard(title: 'Ne yapsın?', icon: Icons.campaign, children: [
          TextField(controller: _label, decoration: const InputDecoration(labelText: 'Ad (listede görünür)')),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'speak', label: Text('Konuşma'), icon: Icon(Icons.campaign)),
              ButtonSegment(value: 'music', label: Text('Şarkı'), icon: Icon(Icons.music_note)),
              ButtonSegment(value: 'both', label: Text('İkisi'), icon: Icon(Icons.queue_music)),
            ],
            selected: {a.type},
            onSelectionChanged: (s) => setState(() => a.type = s.first),
          ),
          const SizedBox(height: 12),
          if (a.type != 'music') ...[
            TextField(
              controller: _text,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Söylenecek metin',
                helperText: '{ad}, {saat}, {gün}, {tarih}, {selam} yazılabilir.',
                border: OutlineInputBorder(),
              ),
            ),
            LabeledSlider(
              label: 'Kaç kez söylesin',
              value: a.repeat.toDouble(),
              min: 1,
              max: 5,
              divisions: 4,
              format: (v) => '${v.round()} kez',
              onChanged: (v) => setState(() => a.repeat = v.round()),
            ),
            if (a.repeat > 1)
              LabeledSlider(
                label: 'Tekrarlar arası',
                value: a.gapSeconds.toDouble(),
                min: 0,
                max: 30,
                divisions: 30,
                format: (v) => '${v.round()} sn',
                onChanged: (v) => setState(() => a.gapSeconds = v.round()),
              ),
          ],
          if (a.type != 'speak')
            DropdownButtonFormField<String>(
              value: songs.any((s) => s.id == a.songId) ? a.songId : null,
              decoration: const InputDecoration(labelText: 'Şarkı', helperText: 'Boş bırakılırsa ilk şarkı çalar.'),
              items: [
                for (final s in songs)
                  DropdownMenuItem(
                    value: s.id,
                    child: Text(profiles.songAvailable(s) ? s.name : '${s.name} (dosya yok)'),
                  ),
              ],
              onChanged: (v) => setState(() => a.songId = v ?? ''),
            ),
        ]),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Şimdi dene'),
              onPressed: () {
                a.text = _text.text.trim();
                context.read<SchedulerService>().fire(Announcement.fromJson(a.toJson()));
                showSnack(context, 'Duyuru çalınıyor');
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: FilledButton.icon(icon: const Icon(Icons.check), label: const Text('Tamam'), onPressed: _done)),
        ]),
      ],
    );
  }
}
