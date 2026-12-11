import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/music_service.dart';
import '../../../services/profile_service.dart';
import 'common.dart';

/// Şarkılar: dosya yükleme, deneme, isteyince çalınacak sözler.
class MusicScreen extends StatelessWidget {
  const MusicScreen({super.key});

  static const _audioExt = ['mp3', 'wav', 'ogg', 'm4a', 'aac', 'flac'];

  Future<void> _addSong(BuildContext context, {Song? existing}) async {
    final picked = await pickFileBytes(extensions: _audioExt);
    if (picked == null || !context.mounted) return;
    final profiles = context.read<ProfileService>();
    await profiles.addSongBytes(picked.bytes, picked.name, existing: existing);
    if (context.mounted) showSnack(context, existing == null ? 'Şarkı eklendi' : 'Şarkı dosyası yüklendi');
  }

  Future<void> _editSong(BuildContext context, Song s) async {
    final name = TextEditingController(text: s.name);
    final words = TextEditingController(text: s.keywords.join('\n'));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Şarkıyı düzenle'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Şarkının adı')),
            const SizedBox(height: 10),
            TextField(
              controller: words,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Bu şarkıyı çağıran sözler',
                helperText: 'Her satıra bir tane. Ör: okul şarkısı, iz akademi şarkısı',
                border: OutlineInputBorder(),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kaydet')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await context.read<ProfileService>().update((p) {
      s.name = name.text.trim().isEmpty ? s.name : name.text.trim();
      s.keywords = words.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final music = context.watch<MusicService>();
    final p = profiles.profile;

    return AdminPage(
      title: 'Müzik',
      floating: FloatingActionButton.extended(
        onPressed: () => _addSong(context),
        icon: const Icon(Icons.library_music),
        label: const Text('Şarkı ekle'),
      ),
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Şarkı çalarken robot dinlemez; yüze dokununca şarkı durur. '
            'Çocuklar "şarkı söyle" deyince ilk şarkı (veya sözüne uyan şarkı) çalar. '
            'Belli saatlerde çalması için Zamanlı Duyurular ekranında "Şarkı" türünde duyuru ekleyin.',
            style: TextStyle(color: Colors.black54),
          ),
        ),
        if (music.isActive)
          Card(
            color: Colors.green.shade50,
            child: ListTile(
              leading: const Icon(Icons.graphic_eq, color: Colors.green),
              title: Text('Çalıyor: ${music.current?.name ?? ''}'),
              trailing: FilledButton.icon(
                onPressed: music.stop,
                icon: const Icon(Icons.stop),
                label: const Text('Durdur'),
              ),
            ),
          ),
        if (p.songs.isEmpty)
          const Padding(
            padding: EdgeInsets.all(30),
            child: Text('Henüz şarkı yok. Sağ alttaki düğmeyle telefondaki/tabletteki bir ses dosyasını ekleyin.',
                textAlign: TextAlign.center),
          ),
        for (final s in p.songs)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: profiles.songAvailable(s) ? kAdminBlue : Colors.orange,
                  foregroundColor: Colors.white,
                  child: Icon(profiles.songAvailable(s) ? Icons.music_note : Icons.file_upload),
                ),
                title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(profiles.songAvailable(s)
                    ? (s.keywords.isEmpty ? 'Özel sözü yok' : 'Sözler: ${s.keywords.join(', ')}')
                    : 'Ses dosyası yüklenmedi. Yükle düğmesine basın.'),
                trailing: Wrap(spacing: 2, children: [
                  if (profiles.songAvailable(s))
                    IconButton(
                      tooltip: 'Çal',
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () => music.play(s),
                    ),
                  IconButton(
                    tooltip: 'Dosya yükle / değiştir',
                    icon: const Icon(Icons.upload_file),
                    onPressed: () => _addSong(context, existing: s),
                  ),
                  IconButton(tooltip: 'Düzenle', icon: const Icon(Icons.edit), onPressed: () => _editSong(context, s)),
                  IconButton(
                    tooltip: 'Sil',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await confirmDialog(context, 'Silinsin mi?', '"${s.name}" silinecek.', ok: 'Sil')) {
                        await profiles.deleteSong(s);
                      }
                    },
                  ),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}
