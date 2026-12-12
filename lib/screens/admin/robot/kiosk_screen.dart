import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../services/kiosk_service.dart';
import '../../../services/profile_service.dart';
import '../../../services/remote_panel_service.dart';
import '../../../services/storage_service.dart';
import 'common.dart';

/// Tablet olarak robotun içinde çalışma ayarları ve uzaktan yönetim.
class KioskScreen extends StatefulWidget {
  const KioskScreen({super.key});

  @override
  State<KioskScreen> createState() => _KioskScreenState();
}

class _KioskScreenState extends State<KioskScreen> {
  bool? _isLauncher;

  @override
  void initState() {
    super.initState();
    context.read<KioskService>().isLauncher().then((v) {
      if (mounted) setState(() => _isLauncher = v);
    });
    context.read<RemotePanelService>().refreshAddresses();
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final kiosk = context.watch<KioskService>();
    final remote = context.watch<RemotePanelService>();
    final storage = context.watch<StorageService>();
    final p = profiles.profile;
    final k = p.kiosk;

    return AdminPage(
      title: 'Tablet ve Uzaktan Yönetim',
      children: [
        SectionCard(title: 'Ekran', icon: Icons.tablet_android, children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Ekran hiç kapanmasın'),
            value: k.keepScreenOn,
            onChanged: (v) => profiles.update((_) => k.keepScreenOn = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tam ekran (durum ve gezinme çubuklarını gizle)'),
            value: k.immersive,
            onChanged: (v) => profiles.update((_) => k.immersive = v),
          ),
          DropdownButtonFormField<String>(
            value: k.orientation,
            decoration: const InputDecoration(labelText: 'Ekran yönü'),
            items: const [
              DropdownMenuItem(value: 'landscape', child: Text('Yatay (robottaki gibi)')),
              DropdownMenuItem(value: 'portrait', child: Text('Dikey')),
              DropdownMenuItem(value: 'auto', child: Text('Otomatik döndür')),
            ],
            onChanged: (v) => profiles.update((_) => k.orientation = v ?? 'landscape'),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Üst çubuğu göster'),
            subtitle: const Text('Ayarlar, klavye ve dinleme düğmeleri yüzün üstünde görünür. Robotta kapalı tutun.'),
            value: k.showTopBar,
            onChanged: (v) => profiles.update((_) => k.showTopBar = v),
          ),
          LabeledSlider(
            label: 'Gizli köşe basılı tutma',
            value: k.adminHoldSeconds.toDouble(),
            min: 1,
            max: 10,
            divisions: 9,
            format: (v) => '${v.round()} sn',
            onChanged: (v) => profiles.update((_) => k.adminHoldSeconds = v.round()),
          ),
          const Text(
            'Yönetim paneline girmek için yüzün sol üst köşesine bu süre kadar basılı tutun; '
            'tutarken köşede dolan bir halka görünür. Sağ üst köşe klavyeyi açar.',
            style: TextStyle(color: Colors.black54, fontSize: 13),
          ),
        ]),
        SectionCard(
          title: 'Çalışma saatleri',
          subtitle: '"Mesai dışı uyku" özelliği açıksa bu saatler dışında robot uyur: dinlemez, konuşmaz. '
              'Zamanlı duyurular da uykuda çalmaz.',
          icon: Icons.bedtime,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mesai dışı uyku'),
              value: p.featureSetting('sleepSchedule'),
              onChanged: (v) => profiles.update((pp) => pp.features['sleepSchedule'] = v),
            ),
            Row(children: [
              const Text('Başlangıç'),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () async {
                  final t = await pickTime(context, k.workStart);
                  if (t != null) await profiles.update((_) => k.workStart = t);
                },
                child: Text(k.workStart),
              ),
              const SizedBox(width: 24),
              const Text('Bitiş'),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () async {
                  final t = await pickTime(context, k.workEnd);
                  if (t != null) await profiles.update((_) => k.workEnd = t);
                },
                child: Text(k.workEnd),
              ),
            ]),
            const SizedBox(height: 8),
            DaysPicker(days: k.workDays, onChanged: (d) => profiles.update((_) => k.workDays = d)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Uykuda ekranı karart'),
              value: k.dimWhenSleeping,
              onChanged: (v) => profiles.update((_) => k.dimWhenSleeping = v),
            ),
          ],
        ),
        if (kiosk.isAndroid)
          SectionCard(
            title: 'Robot modu (Android)',
            icon: Icons.lock,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Açılışta uygulamaya sabitle'),
                subtitle: const Text('Geri ve ana ekran tuşları uygulamadan çıkaramaz. '
                    'Android ilk seferde onay sorabilir.'),
                value: k.lockOnStart,
                onChanged: (v) async {
                  await profiles.update((_) => k.lockOnStart = v);
                  if (v) {
                    await kiosk.lockToApp();
                  } else {
                    await kiosk.unlock();
                  }
                },
              ),
              Row(children: [
                OutlinedButton.icon(
                  onPressed: kiosk.lockToApp,
                  icon: const Icon(Icons.lock),
                  label: const Text('Şimdi sabitle'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: kiosk.unlock,
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Sabitlemeyi kaldır'),
                ),
              ]),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ana ekran uygulaması yap'),
                subtitle: const Text('Açıkken tablet açıldığında ve Ana Ekran tuşuna basılınca robot yüzü gelir. '
                    'Android bir kez "hangi ana ekran" diye sorar; bu uygulamayı ve "Her zaman"ı seçin.'),
                value: _isLauncher ?? false,
                onChanged: _isLauncher == null
                    ? null
                    : (v) async {
                        await kiosk.setLauncher(v);
                        final now = await kiosk.isLauncher();
                        if (mounted) setState(() => _isLauncher = now);
                      },
              ),
            ],
          ),
        SectionCard(
          title: 'Uzaktan yönetim paneli',
          subtitle: 'Aynı Wi-Fi ağındaki bir bilgisayar veya telefondan tarayıcıyla robotu yönetin: '
              'konuşturun, şarkı çalın, duyuru deneyin, profil yükleyin. İnternete açık değildir.',
          icon: Icons.wifi,
          children: [
            if (storage.isDefaultPassword)
              Card(
                color: Colors.orange.shade50,
                child: const ListTile(
                  leading: Icon(Icons.warning_amber, color: Colors.orange),
                  title: Text('Önce yönetim şifresini değiştirin'),
                  subtitle: Text('Şifre 1234 iken uzaktan erişim açılmaz. Ayarlar ekranından değiştirebilirsiniz.'),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Uzaktan yönetimi aç'),
              value: p.featureSetting('remotePanel'),
              onChanged: (v) => profiles.update((pp) => pp.features['remotePanel'] = v),
            ),
            Row(children: [
              const Text('Bağlantı noktası (port): '),
              SizedBox(
                width: 100,
                child: TextFormField(
                  initialValue: '${p.remotePort}',
                  keyboardType: TextInputType.number,
                  onFieldSubmitted: (v) {
                    final port = int.tryParse(v);
                    if (port != null && port > 1023 && port < 65536) {
                      profiles.update((pp) => pp.remotePort = port);
                    }
                  },
                ),
              ),
            ]),
            const SizedBox(height: 8),
            if (remote.error.isNotEmpty) Text(remote.error, style: const TextStyle(color: Colors.red)),
            if (remote.running) ...[
              const Text('Tarayıcıda şu adreslerden birini açın:', style: TextStyle(fontWeight: FontWeight.w600)),
              for (final a in remote.addresses) SelectableText(a, style: const TextStyle(fontSize: 18, color: kAdminBlue)),
              if (remote.addresses.isEmpty) const Text('Tablet bir Wi-Fi ağına bağlı görünmüyor.'),
              const SizedBox(height: 4),
              const Text('Kullanıcı adı boş kalabilir; şifre yönetim paneli şifresidir.',
                  style: TextStyle(color: Colors.black54, fontSize: 13)),
            ],
          ],
        ),
      ],
    );
  }
}
