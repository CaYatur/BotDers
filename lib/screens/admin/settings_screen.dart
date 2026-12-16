import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import '../../services/storage_service.dart';
import '../../services/profile_service.dart';
import '../../services/model_service.dart';
import '../../services/voice_service.dart';
import '../../services/stt_tuner.dart';
import '../../services/system_stt.dart';
import '../../widgets/mic_status_panel.dart';
import '../model_setup_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _currentPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _botNameCtrl = TextEditingController();
  String? _message;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _botNameCtrl.text = context.read<ProfileService>().botName;
    });
  }

  @override
  void dispose() {
    _currentPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _botNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    final storage = context.read<StorageService>();

    if (!storage.checkPassword(_currentPasswordCtrl.text)) {
      setState(() {
        _message = 'Mevcut şifre yanlış!';
        _isError = true;
      });
      return;
    }

    if (_newPasswordCtrl.text.isEmpty) {
      setState(() {
        _message = 'Yeni şifre boş olamaz!';
        _isError = true;
      });
      return;
    }

    if (_newPasswordCtrl.text != _confirmPasswordCtrl.text) {
      setState(() {
        _message = 'Yeni şifreler eşleşmiyor!';
        _isError = true;
      });
      return;
    }

    await storage.updatePassword(_newPasswordCtrl.text);
    _currentPasswordCtrl.clear();
    _newPasswordCtrl.clear();
    _confirmPasswordCtrl.clear();
    setState(() {
      _message = 'Şifre başarıyla değiştirildi!';
      _isError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Ayarlar'),
        backgroundColor: const Color(0xFF283593),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.lock_outline, color: Color(0xFFFF9800)),
                        SizedBox(width: 8),
                        Text(
                          'Şifre Değiştir',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _currentPasswordCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Mevcut Şifre',
                        prefixIcon: const Icon(Icons.key),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _newPasswordCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Yeni Şifre',
                        prefixIcon: const Icon(Icons.lock_open),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _confirmPasswordCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Yeni Şifre (Tekrar)',
                        prefixIcon: const Icon(Icons.lock),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onSubmitted: (_) => _changePassword(),
                    ),
                    const SizedBox(height: 16),
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          _message!,
                          style: TextStyle(
                            color: _isError ? Colors.red : Colors.green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _changePassword,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF9800),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Şifreyi Değiştir', style: TextStyle(fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            _buildModelManagementCard(context),
            const SizedBox(height: 20),
            _buildVoiceModelSelectionCard(context),
            const SizedBox(height: 20),
            _buildListeningCard(context),
            const SizedBox(height: 20),
            _buildMascotSelectionCard(context),
            const SizedBox(height: 20),
            _buildThemeCard(context),
            const SizedBox(height: 20),
            _buildDisplaySettingsCard(context),
            const SizedBox(height: 20),
            _buildBotNameCard(context),
            const SizedBox(height: 20),
            _buildLessonTimeSettingsCard(context),
            const SizedBox(height: 20),
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.info_outline, color: Color(0xFF2196F3)),
                        SizedBox(width: 8),
                        Text(
                          'Uygulama Hakkında',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text('BotDers - Sesli Ders Programı Asistanı'),
                    const SizedBox(height: 4),
                    const Text('Versiyon: 1.0.7'),
                    const SizedBox(height: 4),
                    Text(
                      'Tüm veriler cihazda yerel olarak saklanır.',
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                    const SizedBox(height: 4),
                    const Text('cayadev.com tarafından geliştirildi.'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _speedLabel(double speed) {
    if (speed <= 0.6) return 'Çok Yavaş (Robotik)';
    if (speed <= 0.75) return 'Yavaş';
    if (speed <= 0.95) return 'Normal';
    if (speed <= 1.2) return 'Hızlı';
    if (speed <= 1.5) return 'Çok Hızlı';
    return 'Süper Hızlı';
  }

  Widget _buildVoiceModelSelectionCard(BuildContext context) {
    final modelService = context.watch<ModelService>();
    final voiceService = context.watch<VoiceService>();

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.multitrack_audio, color: Color(0xFF673AB7)),
                SizedBox(width: 8),
                Text('Ses Modeli Seçimi',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            const Text('TTS (Konuşma Sesi)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.grey)),
            const SizedBox(height: 8),
            ...ModelService.availableTtsModels.map((model) {
              final isActive = modelService.activeTtsId == model.id;
              final isDownloaded = modelService.isTtsModelDownloaded(model);
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Icon(
                  isActive ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: isActive ? const Color(0xFF673AB7) : Colors.grey,
                ),
                title: Text(model.name, style: TextStyle(fontWeight: isActive ? FontWeight.bold : FontWeight.normal)),
                subtitle: Text(model.description, style: const TextStyle(fontSize: 11)),
                trailing: isDownloaded
                    ? const Icon(Icons.check_circle, color: Colors.green, size: 20)
                    : modelService.isDownloading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : IconButton(
                            icon: const Icon(Icons.download, size: 20),
                            onPressed: () async {
                              await modelService.downloadTtsModel(model);
                              if (!context.mounted) return;
                              final voice = context.read<VoiceService>();
                              await voice.reinitialize();
                            },
                          ),
                onTap: isDownloaded
                    ? () async {
                        modelService.setActiveTts(model.id);
                        if (!context.mounted) return;
                        final voice = context.read<VoiceService>();
                        await voice.reinitialize();
                      }
                    : null,
              );
            }),
            const Divider(),
            // Voice speed slider
            const Text('Konuşma Hızı',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.grey)),
            Row(
              children: [
                const Icon(Icons.slow_motion_video, size: 18, color: Colors.grey),
                Expanded(
                  child: Slider(
                    value: voiceService.ttsSpeed,
                    min: 0.5,
                    max: 1.8,
                    divisions: 13,
                    label: _speedLabel(voiceService.ttsSpeed),
                    onChanged: (v) {
                      voiceService.ttsSpeed = v;
                    },
                  ),
                ),
                const Icon(Icons.speed, size: 18, color: Colors.grey),
              ],
            ),
            Center(
              child: Text(
                _speedLabel(voiceService.ttsSpeed),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
            const Divider(),
            const Text('STT (Ses Tanıma)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.grey)),
            const SizedBox(height: 8),
            ...ModelService.availableSttModels.map((model) {
              final isActive = modelService.activeSttId == model.id;
              final isDownloaded = modelService.isSttModelDownloaded(model);
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Icon(
                  isActive ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: isActive ? const Color(0xFF673AB7) : Colors.grey,
                ),
                title: Text(model.name, style: TextStyle(fontWeight: isActive ? FontWeight.bold : FontWeight.normal)),
                subtitle: Text(model.description, style: const TextStyle(fontSize: 11)),
                trailing: isDownloaded
                    ? const Icon(Icons.check_circle, color: Colors.green, size: 20)
                    : modelService.isDownloading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : IconButton(
                            icon: const Icon(Icons.download, size: 20),
                            onPressed: () async {
                              await modelService.downloadSttModelOption(model);
                              if (!context.mounted) return;
                              final voice = context.read<VoiceService>();
                              await voice.reinitialize();
                            },
                          ),
                onTap: isDownloaded
                    ? () async {
                        modelService.setActiveStt(model.id);
                        if (!context.mounted) return;
                        final voice = context.read<VoiceService>();
                        await voice.reinitialize();
                      }
                    : null,
              );
            }),
          ],
        ),
      ),
    );
  }

  static String _sttName(String id) => ModelService.availableSttModels
      .firstWhere((m) => m.id == id, orElse: () => ModelService.availableSttModels.first)
      .name;

  static const _micSourceNames = {
    'voiceRecognition': 'Ses tanıma (önerilen)',
    'mic': 'Düz mikrofon',
    'voiceCommunication': 'Görüşme (cihazın gürültü engellemesiyle)',
    'camcorder': 'Kamera mikrofonu',
    'unprocessed': 'İşlenmemiş ham ses',
  };

  /// Bu tablete özel dinleme ayarları: hız testi, model seçimi, iş parçacığı, mikrofon.
  Widget _buildListeningCard(BuildContext context) {
    final storage = context.watch<StorageService>();
    final tuner = context.watch<SttTuner>();
    final voice = context.watch<VoiceService>();
    final models = context.watch<ModelService>();
    final bench = tuner.activeBenchMs;
    final threads = storage.sttThreads;
    const grey = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.grey);

    Future<void> applyThreads(int v) async {
      await storage.setSttThreads(v);
      VoiceService.sttThreadsOverride = v;
      await voice.reinitialize();
    }

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.hearing, color: Color(0xFF673AB7)),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Dinleme ve Hız (bu cihaz)',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Bu ayarlar yalnızca bu cihazda geçerlidir; profil dışa aktarılınca taşınmaz.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            const Text('Ses tanıma motoru', style: grey),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Şu an: ${SttEngines.label(voice.activeEngine)} (${voice.engineChoice.reason})',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                DropdownButton<String>(
                  value: SttEngines.all.contains(storage.sttEngine) ? storage.sttEngine : SttEngines.auto,
                  items: [
                    for (final e in SttEngines.all)
                      if (e != SttEngines.system || Platform.isAndroid)
                        DropdownMenuItem(value: e, child: Text(SttEngines.label(e), style: const TextStyle(fontSize: 13))),
                  ],
                  onChanged: (v) async {
                    if (v == null || v == storage.sttEngine) return;
                    await storage.setSttEngine(v);
                    if (v == SttEngines.seda && !models.isSedaReady) await models.downloadSeda();
                    await voice.switchEngine(v);
                  },
                ),
              ],
            ),
            if (Platform.isAndroid)
              Text('Android ses tanıma: ${voice.sysInfo.description}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            Text(
              models.isSedaReady
                  ? 'Hafif model (Seda) indirilmiş.'
                  : 'Hafif model (Seda) indirilmemiş; Android ses tanıma yoksa ya da internet yoksa gerekir.',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            if (!models.isSedaReady)
              TextButton.icon(
                icon: const Icon(Icons.download, size: 18),
                label: Text('Seda\'yı indir (${ModelService.sedaModel.sizeMb} MB)'),
                onPressed: models.isDownloading
                    ? null
                    : () async {
                        if (await models.downloadSeda()) {
                          voice.decideEngine();
                          if (voice.activeEngine == SttEngines.seda) await voice.reinitialize();
                        }
                      },
              ),
            if (Platform.isAndroid) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Android tanımasında internetsiz çalışmayı tercih et'),
                subtitle: const Text(
                    'Google uygulamasında Türkçe çevrimdışı konuşma paketi indirilmişse internet olmadan da tanır. '
                    'Paket yoksa açık bırakmak tanımayı bozabilir.'),
                value: storage.sysSttPreferOffline,
                onChanged: (v) async {
                  await storage.setSysSttPreferOffline(v);
                  voice.sysPreferOffline = v;
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Dinlemeye başlarken çıkan bip sesini kıs'),
                value: storage.sysSttMuteBeep,
                onChanged: (v) async {
                  await storage.setSysSttMuteBeep(v);
                  voice.sysMuteBeep = v;
                },
              ),
            ],
            const SizedBox(height: 8),
            MicStatusPanel(voice: voice),
            const SizedBox(height: 12),
            const Text('Ses tanıma hızı (Whisper)', style: grey),
            const SizedBox(height: 4),
            Text(
              bench == null
                  ? '${models.activeSttId} için henüz hız testi yapılmadı.'
                  : '${models.activeSttId}, ${VoiceService.sttThreadCount()} iş parçacığı: '
                      'bir cümleyi ${(bench / 1000).toStringAsFixed(1)} saniyede tanıyor.',
              style: const TextStyle(fontSize: 13),
            ),
            if (voice.lastSttMs != null)
              Text(
                'Son konuşma: ${(voice.lastSttAudioMs / 1000).toStringAsFixed(1)} sn ses, '
                '${(voice.lastSttMs! / 1000).toStringAsFixed(1)} sn\'de tanındı.',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            if (storage.sttAvoid.isNotEmpty || voice.sttFallbackFrom != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber, size: 18, color: Colors.orange),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${{...storage.sttAvoid, if (voice.sttFallbackFrom != null) voice.sttFallbackFrom!}.map(_sttName).join(', ')} '
                        'bu cihazda açılamadı (bellek yetmedi), yerine daha hafif model kullanılıyor.',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    if (storage.sttAvoid.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          storage.setSttAvoid({});
                          models.avoidStt = {};
                        },
                        child: const Text('Yeniden dene'),
                      ),
                  ],
                ),
              ),
            if (tuner.status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(tuner.status, style: const TextStyle(fontSize: 12, color: Color(0xFF673AB7))),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  icon: tuner.running
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.speed),
                  label: const Text('Hız testi yap'),
                  onPressed: tuner.running || !voice.canListen
                      ? null
                      : () => tuner.runTest(autoSwitch: storage.sttAutoPick),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Yavaşsa daha hafif modele geç'),
              subtitle: const Text(
                  'Model ilk kez açıldığında hız testi yapılır; sınırı aşarsa bir alt modele (Turbo → Small → Base) geçilir.'),
              value: storage.sttAutoPick,
              onChanged: (v) => storage.setSttAutoPick(v),
            ),
            Text('Yavaş sayılma sınırı: ${(storage.sttSlowLimitMs / 1000).toStringAsFixed(1)} sn', style: grey),
            Slider(
              value: (storage.sttSlowLimitMs / 1000).clamp(2.0, 15.0),
              min: 2,
              max: 15,
              divisions: 26,
              label: '${(storage.sttSlowLimitMs / 1000).toStringAsFixed(1)} sn',
              onChanged: (v) => storage.setSttSlowLimitMs((v * 1000).round()),
            ),
            Row(
              children: [
                const Expanded(child: Text('İş parçacığı sayısı', style: grey)),
                DropdownButton<int>(
                  value: const [0, 1, 2, 3, 4, 6].contains(threads) ? threads : 0,
                  items: [
                    DropdownMenuItem(
                        value: 0, child: Text('Otomatik (${VoiceService.sttThreadCount()})')),
                    for (final n in const [1, 2, 3, 4, 6]) DropdownMenuItem(value: n, child: Text('$n')),
                  ],
                  onChanged: (v) {
                    if (v != null && v != threads) applyThreads(v);
                  },
                ),
              ],
            ),
            const Text(
              'Tabletlerde 2 genellikle en akıcısıdır; çok iş parçacığı tableti ısıtıp yavaşlatabilir.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            if (Platform.isAndroid) ...[
              const Divider(height: 28),
              const Text('Mikrofon', style: grey),
              Row(
                children: [
                  const Expanded(child: Text('Mikrofon kaynağı')),
                  DropdownButton<String>(
                    value: _micSourceNames.containsKey(storage.micSource) ? storage.micSource : 'voiceRecognition',
                    items: [
                      for (final e in _micSourceNames.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 13))),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      await storage.setMicSource(v);
                      await storage.setMicCfgIndex(0);
                      voice.micSource = v;
                    },
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Cihazın otomatik ses yükseltmesi'),
                subtitle: const Text(
                    'Ucuz mikrofonlarda arka plan uğultusunu da büyütüyorsa kapatın; uygulama sesi kendisi de yükseltir.'),
                value: storage.micAutoGain,
                onChanged: (v) async {
                  await storage.setMicAutoGain(v);
                  await storage.setMicCfgIndex(0);
                  voice.micAutoGain = v;
                },
              ),
              const Text(
                'Robot çocukları kötü duyuyorsa önce "Ses tanıma", olmazsa "Düz mikrofon" ya da "Görüşme" deneyin. '
                'Değişiklik bir sonraki dinlemede geçerli olur.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMascotSelectionCard(BuildContext context) {
    final storage = context.read<StorageService>();
    final currentMascot = storage.selectedMascot;
    final headOnly = storage.mascotHeadOnly;
    final mascotSize = storage.mascotSize;

    const mascots = [
      {'id': 'robot', 'name': 'Robot', 'icon': Icons.smart_toy, 'color': Color(0xFF4FC3F7)},
      {'id': 'cat', 'name': 'Kedi', 'icon': Icons.pets, 'color': Color(0xFFFF8A65)},
      {'id': 'owl', 'name': 'Baykuş', 'icon': Icons.school, 'color': Color(0xFF8D6E63)},
      {'id': 'alien', 'name': 'Uzaylı', 'icon': Icons.rocket_launch, 'color': Color(0xFF66BB6A)},
    ];

    const sizes = [
      {'id': 'small', 'name': 'Küçük', 'icon': Icons.photo_size_select_small},
      {'id': 'medium', 'name': 'Orta', 'icon': Icons.photo_size_select_large},
      {'id': 'large', 'name': 'Büyük', 'icon': Icons.fullscreen},
      {'id': 'fullscreen', 'name': 'Tam Ekran', 'icon': Icons.fit_screen},
    ];

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.face, color: Color(0xFF9C27B0)),
                SizedBox(width: 8),
                Text('Maskot Seçimi',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: mascots.map((m) {
                final isSelected = currentMascot == m['id'];
                return GestureDetector(
                  onTap: () async {
                    await storage.setSelectedMascot(m['id'] as String);
                    setState(() {});
                  },
                  child: Container(
                    width: 80,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (m['color'] as Color).withOpacity(0.2)
                          : Colors.grey.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? m['color'] as Color : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(m['icon'] as IconData, color: m['color'] as Color, size: 32),
                        const SizedBox(height: 4),
                        Text(m['name'] as String,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            )),
                        if (isSelected)
                          const Icon(Icons.check_circle, color: Colors.green, size: 16),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const Divider(height: 24),
            // Head only toggle (robot only)
            if (currentMascot == 'robot')
              SwitchListTile(
                title: const Text('Sadece Kafa', style: TextStyle(fontSize: 14)),
                subtitle: const Text('Robot maskotun sadece kafasını göster', style: TextStyle(fontSize: 12)),
                value: headOnly,
                contentPadding: EdgeInsets.zero,
                dense: true,
                onChanged: (v) async {
                  await storage.setMascotHeadOnly(v);
                  setState(() {});
                },
              ),
            const SizedBox(height: 8),
            const Text('Maskot Boyutu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(
              children: sizes.map((s) {
                final isSelected = mascotSize == s['id'];
                return Expanded(
                  child: GestureDetector(
                    onTap: () async {
                      await storage.setMascotSize(s['id'] as String);
                      setState(() {});
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF9C27B0).withOpacity(0.15) : Colors.grey.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected ? const Color(0xFF9C27B0) : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(s['icon'] as IconData,
                              color: isSelected ? const Color(0xFF9C27B0) : Colors.grey, size: 24),
                          const SizedBox(height: 2),
                          Text(s['name'] as String,
                              style: TextStyle(fontSize: 11,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const Divider(height: 24),
            // Chat display mode
            const Text('Sohbet Görünümü', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            ..._buildChatDisplayOptions(storage),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildChatDisplayOptions(StorageService storage) {
    final chatMode = storage.chatDisplayMode;
    const modes = [
      {'id': 'visible', 'name': 'Görünür', 'icon': Icons.chat_bubble, 'desc': 'Sohbet balonu normal boyutta'},
      {'id': 'compact', 'name': 'Küçük', 'icon': Icons.chat_bubble_outline, 'desc': 'Sohbet balonu küçük, maskot büyük'},
      {'id': 'hidden', 'name': 'Gizli', 'icon': Icons.visibility_off, 'desc': 'Sohbet gizli, sadece maskot'},
    ];

    return modes.map((m) {
      final isSelected = chatMode == m['id'];
      return ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(
          m['icon'] as IconData,
          color: isSelected ? const Color(0xFF9C27B0) : Colors.grey,
        ),
        title: Text(m['name'] as String,
            style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, fontSize: 13)),
        subtitle: Text(m['desc'] as String, style: const TextStyle(fontSize: 11)),
        trailing: isSelected ? const Icon(Icons.check_circle, color: Color(0xFF9C27B0), size: 20) : null,
        onTap: () async {
          await storage.setChatDisplayMode(m['id'] as String);
          setState(() {});
        },
      );
    }).toList();
  }

  Widget _buildThemeCard(BuildContext context) {
    final storage = context.read<StorageService>();
    final currentTheme = storage.themeMode;

    const themes = [
      {'id': 'default', 'name': 'Varsayılan', 'colors': [Color(0xFF1A237E), Color(0xFF3949AB)], 'icon': Icons.color_lens},
      {'id': 'black', 'name': 'Siyah', 'colors': [Color(0xFF000000), Color(0xFF1A1A1A)], 'icon': Icons.dark_mode},
      {'id': 'dark_blue', 'name': 'Koyu Mavi', 'colors': [Color(0xFF0D1B2A), Color(0xFF253545)], 'icon': Icons.water},
      {'id': 'dark_green', 'name': 'Koyu Yeşil', 'colors': [Color(0xFF0B1A0B), Color(0xFF2E5E2E)], 'icon': Icons.park},
      {'id': 'dark_red', 'name': 'Koyu Kırmızı', 'colors': [Color(0xFF1A0B0B), Color(0xFF5E2E2E)], 'icon': Icons.local_fire_department},
      {'id': 'dark_purple', 'name': 'Koyu Mor', 'colors': [Color(0xFF1A0B2E), Color(0xFF3F2B6E)], 'icon': Icons.auto_awesome},
    ];

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.palette, color: Color(0xFFE91E63)),
                SizedBox(width: 8),
                Text('Tema / Arka Plan',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: themes.map((t) {
                final isSelected = currentTheme == t['id'];
                final colors = t['colors'] as List<Color>;
                return GestureDetector(
                  onTap: () async {
                    await storage.setThemeMode(t['id'] as String);
                    setState(() {});
                  },
                  child: Container(
                    width: 90,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: colors,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? Colors.amber : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(t['icon'] as IconData, color: Colors.white, size: 28),
                        const SizedBox(height: 4),
                        Text(t['name'] as String,
                            style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w500)),
                        if (isSelected)
                          const Icon(Icons.check_circle, color: Colors.amber, size: 16),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const Divider(height: 24),
            // Custom color option
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.edit, color: currentTheme == 'custom' ? Colors.amber : Colors.grey),
              title: Text('Özel Renkler',
                  style: TextStyle(
                    fontWeight: currentTheme == 'custom' ? FontWeight.bold : FontWeight.normal,
                    fontSize: 14,
                  )),
              subtitle: const Text('Kendi renklerini seç', style: TextStyle(fontSize: 11)),
              trailing: currentTheme == 'custom'
                  ? const Icon(Icons.check_circle, color: Colors.amber, size: 20)
                  : null,
              onTap: () async {
                await storage.setThemeMode('custom');
                setState(() {});
              },
            ),
            if (currentTheme == 'custom') ...[
              const SizedBox(height: 8),
              _buildColorRow('Üst Renk', storage.customBgColor1, (c) async {
                await storage.setCustomBgColors(c, storage.customBgColor2, storage.customBgColor3);
                setState(() {});
              }),
              _buildColorRow('Orta Renk', storage.customBgColor2, (c) async {
                await storage.setCustomBgColors(storage.customBgColor1, c, storage.customBgColor3);
                setState(() {});
              }),
              _buildColorRow('Alt Renk', storage.customBgColor3, (c) async {
                await storage.setCustomBgColors(storage.customBgColor1, storage.customBgColor2, c);
                setState(() {});
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildColorRow(String label, int colorValue, Future<void> Function(int) onColorChanged) {
    const presetColors = [
      0xFF000000, 0xFF1A237E, 0xFF0D47A1, 0xFF1B5E20, 0xFFB71C1C,
      0xFF4A148C, 0xFF311B92, 0xFFE65100, 0xFF263238, 0xFF3E2723,
      0xFF006064, 0xFF880E4F, 0xFF1A1A2E, 0xFF16213E, 0xFF0F3460,
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 70, child: Text(label, style: const TextStyle(fontSize: 12))),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: presetColors.map((c) {
                  final isSelected = colorValue == c;
                  return GestureDetector(
                    onTap: () => onColorChanged(c),
                    child: Container(
                      width: 32,
                      height: 32,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected ? Colors.amber : Colors.grey.shade300,
                          width: isSelected ? 3 : 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisplaySettingsCard(BuildContext context) {
    final storage = context.read<StorageService>();
    final chatPosition = storage.chatPosition;
    final isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    const positions = [
      {'id': 'center', 'name': 'Orta', 'icon': Icons.vertical_align_center},
      {'id': 'top', 'name': 'Üst', 'icon': Icons.vertical_align_top},
      {'id': 'bottom', 'name': 'Alt', 'icon': Icons.vertical_align_bottom},
    ];

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.tune, color: Color(0xFF00BCD4)),
                SizedBox(width: 8),
                Text('Görünüm Ayarları',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 16),
            // Fullscreen window toggle (desktop only)
            if (isDesktop)
              SwitchListTile(
                title: const Text('Tam Ekran Pencere', style: TextStyle(fontSize: 14)),
                subtitle: const Text('Uygulamayı tam ekran yap', style: TextStyle(fontSize: 12)),
                value: storage.isFullscreen,
                contentPadding: EdgeInsets.zero,
                dense: true,
                onChanged: (v) async {
                  await storage.setIsFullscreen(v);
                  await windowManager.setFullScreen(v);
                  setState(() {});
                },
              ),
            if (isDesktop) const Divider(height: 16),
            // Status text toggle
            SwitchListTile(
              title: const Text('Durum Metni', style: TextStyle(fontSize: 14)),
              subtitle: const Text('"Seni dinliyorum", "Konuşuyorum" yazılarını göster', style: TextStyle(fontSize: 12)),
              value: storage.showStatusText,
              contentPadding: EdgeInsets.zero,
              dense: true,
              onChanged: (v) async {
                await storage.setShowStatusText(v);
                setState(() {});
              },
            ),
            const Divider(height: 16),
            // Chat text size
            const Text('Sohbet Yazı Boyutu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            Row(
              children: [
                const Icon(Icons.text_fields, size: 18, color: Colors.grey),
                Expanded(
                  child: Slider(
                    value: storage.chatTextSize.toDouble(),
                    min: 10,
                    max: 32,
                    divisions: 22,
                    label: '${storage.chatTextSize}',
                    onChanged: (v) async {
                      await storage.setChatTextSize(v.round());
                      setState(() {});
                    },
                  ),
                ),
                Text('${storage.chatTextSize}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
            const Divider(height: 16),
            // Chat position
            const Text('Sohbet Balonu Konumu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(
              children: positions.map((p) {
                final isSelected = chatPosition == p['id'];
                return Expanded(
                  child: GestureDetector(
                    onTap: () async {
                      await storage.setChatPosition(p['id'] as String);
                      setState(() {});
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF00BCD4).withOpacity(0.15) : Colors.grey.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected ? const Color(0xFF00BCD4) : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(p['icon'] as IconData,
                              color: isSelected ? const Color(0xFF00BCD4) : Colors.grey, size: 24),
                          const SizedBox(height: 2),
                          Text(p['name'] as String,
                              style: TextStyle(fontSize: 11,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBotNameCard(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.badge, color: Color(0xFFFF5722)),
                SizedBox(width: 8),
                Text('Bot Adı',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Botun ekranda görünen adını değiştir', style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _botNameCtrl,
                    decoration: InputDecoration(
                      hintText: 'Bot adı...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    final name = _botNameCtrl.text.trim();
                    if (name.isNotEmpty) {
                      await context.read<ProfileService>().update((p) => p.botName = name);
                      setState(() {});
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Bot adı "$name" olarak değiştirildi'), duration: const Duration(seconds: 2)),
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5722),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Kaydet'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLessonTimeSettingsCard(BuildContext context) {
    final storage = context.read<StorageService>();

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.schedule, color: Color(0xFF795548)),
                SizedBox(width: 8),
                Text('Otomatik Ders Saatleri',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 16),
            _buildDurationRow('Ders Süresi (dk)', storage.getLessonDuration(), (v) async {
              await storage.setLessonDuration(v);
              setState(() {});
            }),
            const SizedBox(height: 12),
            _buildDurationRow('Teneffüs Süresi (dk)', storage.getBreakDuration(), (v) async {
              await storage.setBreakDuration(v);
              setState(() {});
            }),
            const SizedBox(height: 12),
            _buildDurationRow('Öğle Arası (dk)', storage.getLunchBreakDuration(), (v) async {
              await storage.setLunchBreakDuration(v);
              setState(() {});
            }),
            const SizedBox(height: 12),
            _buildDurationRow('Öğle Arası, Kaçıncı Ders Sonrası', storage.getLunchBreakAfterLesson(), (v) async {
              await storage.setLunchBreakAfterLesson(v);
              setState(() {});
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildDurationRow(String label, int value, Future<void> Function(int) onChanged) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline, size: 22),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
        ),
        Container(
          width: 40,
          alignment: Alignment.center,
          child: Text('$value', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline, size: 22),
          onPressed: () => onChanged(value + 1),
        ),
      ],
    );
  }

  Widget _buildModelManagementCard(BuildContext context) {
    final modelService = context.watch<ModelService>();
    final ttsReady = modelService.isTtsModelReady;
    final sttReady = modelService.isSttModelReady;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.record_voice_over, color: Color(0xFF4CAF50)),
                SizedBox(width: 8),
                Text(
                  'Ses Modelleri',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _modelStatusRow('TTS (Konuşma)', ttsReady),
            const SizedBox(height: 8),
            _modelStatusRow('STT (Ses Tanıma)', sttReady),
            const SizedBox(height: 16),
            if (!ttsReady || !sttReady)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ModelSetupScreen(
                          onComplete: () async {
                            final voice = context.read<VoiceService>();
                            await voice.reinitialize();
                            if (context.mounted) Navigator.pop(context);
                          },
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.download),
                  label: const Text('Modelleri İndir'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4CAF50),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            if (ttsReady && sttReady)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Modelleri Sil'),
                        content: const Text('Ses modelleri silinecek. Tekrar indirmeniz gerekecek.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil', style: TextStyle(color: Colors.red))),
                        ],
                      ),
                    );
                    if (confirm == true && context.mounted) {
                      await modelService.deleteModels();
                      if (context.mounted) setState(() {});
                    }
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  label: const Text('Modelleri Sil', style: TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _modelStatusRow(String label, bool ready) {
    return Row(
      children: [
        Icon(
          ready ? Icons.check_circle : Icons.cancel,
          color: ready ? Colors.green : Colors.red,
          size: 20,
        ),
        const SizedBox(width: 8),
        Text(label),
        const Spacer(),
        Text(
          ready ? 'Hazır' : 'İndirilmedi',
          style: TextStyle(
            color: ready ? Colors.green : Colors.red,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
