import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../services/profile_service.dart';
import 'common.dart';

/// Profili dışa / içe aktarma ve sıfırlama.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _includeSchool = false;
  bool _keepSchool = true;
  bool _busy = false;

  Future<void> _export({required bool zip}) async {
    final profiles = context.read<ProfileService>();
    setState(() => _busy = true);
    try {
      final base = profiles.exportBaseName;
      final Uint8List bytes = zip
          ? profiles.exportZip(includeSchool: _includeSchool)
          : Uint8List.fromList(utf8.encode(profiles.exportJson(includeSchool: _includeSchool)));
      final path = await saveFileBytes('$base.${zip ? 'zip' : 'json'}', bytes, extensions: [zip ? 'zip' : 'json']);
      if (mounted && path != null) showSnack(context, 'Kaydedildi');
    } catch (e) {
      if (mounted) showSnack(context, 'Kaydedilemedi: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final picked = await pickFileBytes(extensions: ['json', 'zip']);
    if (picked == null || !mounted) return;
    final ok = await confirmDialog(
      context,
      'Profil yüklensin mi?',
      'Botun adı, yüzü, özellikleri, duyuruları, şarkıları ve soru-cevapları "${picked.name}" dosyasındakilerle değişecek.'
          '${_keepSchool ? '' : '\nDosyada okul verisi (sınıf, öğrenci, ders programı) varsa onlar da değişecek.'}',
      ok: 'Yükle',
    );
    if (!ok || !mounted) return;
    final profiles = context.read<ProfileService>();
    setState(() => _busy = true);
    final r = await profiles.importBytes(picked.bytes, picked.name, keepSchool: _keepSchool);
    if (!mounted) return;
    setState(() => _busy = false);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(r.ok ? 'Yüklendi' : 'Yüklenemedi'),
        content: Text([
          r.message,
          if (r.missingSongs.isNotEmpty)
            '\nŞu şarkıların ses dosyası yok, Müzik ekranından yükleyin:\n• ${r.missingSongs.join('\n• ')}',
        ].join('\n')),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    return AdminPage(
      title: 'Profil: Yedekle / Yükle',
      children: [
        SectionCard(
          title: 'Bu profil',
          icon: Icons.smart_toy,
          children: [
            Text('Ad: ${p.botName}'),
            Text('Soru-cevap: ${p.qa.length} · Duyuru: ${p.announcements.length} · Şarkı: ${p.songs.length}'),
          ],
        ),
        SectionCard(
          title: 'Dışa aktar',
          subtitle: 'Profili tek dosya olarak kaydeder. Başka bir tablete aynen kurmak veya yedek almak için.',
          icon: Icons.upload,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Okul verisini de ekle (sınıflar, öğrenciler, ders programı, ders saatleri)'),
              value: _includeSchool,
              onChanged: (v) => setState(() => _includeSchool = v ?? false),
            ),
            Wrap(spacing: 10, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _export(zip: true),
                icon: const Icon(Icons.archive),
                label: const Text('Şarkılarla birlikte (.zip)'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _export(zip: false),
                icon: const Icon(Icons.description),
                label: const Text('Sadece ayarlar (.json)'),
              ),
            ]),
          ],
        ),
        SectionCard(
          title: 'İçe aktar',
          subtitle: 'Hazırlanmış bir profil dosyasını (.json veya .zip) yükler. Ör: İZCAN profili.',
          icon: Icons.download,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bu tabletteki okul verisini koru'),
              value: _keepSchool,
              onChanged: (v) => setState(() => _keepSchool = v ?? true),
            ),
            FilledButton.icon(
              onPressed: _busy ? null : _import,
              icon: const Icon(Icons.file_open),
              label: const Text('Dosya seç ve yükle'),
            ),
          ],
        ),
        SectionCard(
          title: 'Sıfırla',
          subtitle: 'Profili uygulamanın varsayılan haline döndürür. Okul verisi ve şarkı dosyaları silinmez.',
          icon: Icons.restart_alt,
          children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () async {
                if (await confirmDialog(context, 'Sıfırlansın mı?',
                    'Ad, yüz, özellikler, duyurular ve soru-cevaplar varsayılana döner.',
                    ok: 'Sıfırla')) {
                  await profiles.resetToDefault();
                  if (context.mounted) showSnack(context, 'Varsayılana döndü');
                }
              },
              icon: const Icon(Icons.restart_alt),
              label: const Text('Varsayılana döndür'),
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
      ],
    );
  }
}
