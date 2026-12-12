import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/storage_service.dart';
import 'robot/ai_chat_screen.dart';
import 'robot/announcements_screen.dart';
import 'robot/birthdays_screen.dart';
import 'robot/conversation_screen.dart';
import 'robot/days_screen.dart';
import 'robot/face_editor_screen.dart';
import 'robot/features_screen.dart';
import 'robot/games_screen.dart';
import 'robot/interaction_screen.dart';
import 'robot/kiosk_screen.dart';
import 'robot/music_screen.dart';
import 'robot/presence_screen.dart';
import 'robot/profile_screen.dart';
import 'robot/qa_screen.dart';
import 'robot/schedule_link_screen.dart';
import 'robot/stats_screen.dart';
import 'class_management_screen.dart';
import 'student_management_screen.dart';
import 'schedule_management_screen.dart';
import 'lesson_time_settings_screen.dart';
import 'subject_management_screen.dart';
import 'settings_screen.dart';

class AdminPanelScreen extends StatelessWidget {
  const AdminPanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Yönetim Paneli'),
        backgroundColor: const Color(0xFF283593),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 600;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (context.watch<StorageService>().isDefaultPassword) _passwordWarning(context),
                  const Text(
                    'Robot',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1A237E)),
                  ),
                  const SizedBox(height: 4),
                  const Text('Yüz, konuşma, duyurular, müzik ve tablet ayarları',
                      style: TextStyle(fontSize: 15, color: Colors.grey)),
                  const SizedBox(height: 16),
                  _grid(_robotItems(context), isWide, constraints.maxWidth),
                  const SizedBox(height: 28),
                  const Text(
                    'Okul',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1A237E)),
                  ),
                  const SizedBox(height: 4),
                  const Text('Öğrenci ve ders programı yönetimi', style: TextStyle(fontSize: 15, color: Colors.grey)),
                  const SizedBox(height: 16),
                  _grid(_menuItems(context), isWide, constraints.maxWidth),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _grid(List<Widget> items, bool isWide, double maxWidth) {
    if (isWide) {
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: items.map((item) => SizedBox(width: (maxWidth - 56) / 2, child: item)).toList(),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: items.map((item) => Padding(padding: const EdgeInsets.only(bottom: 16), child: item)).toList(),
    );
  }

  Widget _passwordWarning(BuildContext context) {
    return Card(
      color: Colors.orange.shade50,
      margin: const EdgeInsets.only(bottom: 20),
      child: ListTile(
        leading: const Icon(Icons.warning_amber, color: Colors.orange, size: 32),
        title: const Text('Yönetim şifresi hâlâ 1234'),
        subtitle: const Text('Robot çocukların arasında duracak. Şifreyi değiştirmeniz önerilir; '
            'uzaktan yönetim de ancak şifre değişince açılır.'),
        trailing: FilledButton(
          onPressed: () => _changePasswordDialog(context),
          child: const Text('Değiştir'),
        ),
      ),
    );
  }

  Future<void> _changePasswordDialog(BuildContext context) async {
    final a = TextEditingController();
    final b = TextEditingController();
    String? err;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Yeni şifre'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: a, obscureText: true, decoration: const InputDecoration(labelText: 'Yeni şifre')),
            TextField(controller: b, obscureText: true, decoration: const InputDecoration(labelText: 'Yeni şifre (tekrar)')),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: Colors.red))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Sonra')),
            FilledButton(
              onPressed: () async {
                if (a.text.length < 4) {
                  setS(() => err = 'En az 4 karakter olmalı');
                  return;
                }
                if (a.text != b.text) {
                  setS(() => err = 'Şifreler aynı değil');
                  return;
                }
                if (a.text == '1234') {
                  setS(() => err = 'Farklı bir şifre seçin');
                  return;
                }
                await context.read<StorageService>().updatePassword(a.text);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _robotItems(BuildContext context) {
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    return [
      _buildMenuCard(context,
          icon: Icons.face_retouching_natural,
          title: 'Robot Yüzü',
          subtitle: 'Gözler, ağız, renkler, hazır temalar',
          color: const Color(0xFF0E2A78),
          onTap: () => go(const FaceEditorScreen())),
      _buildMenuCard(context,
          icon: Icons.toggle_on,
          title: 'Özellikler',
          subtitle: 'Robotun yaptığı işleri aç / kapat',
          color: const Color(0xFF3949AB),
          onTap: () => go(const FeaturesScreen())),
      _buildMenuCard(context,
          icon: Icons.question_answer,
          title: 'Soru-Cevap',
          subtitle: 'Çocukların sorduğu sorular ve cevaplar',
          color: const Color(0xFF00897B),
          onTap: () => go(const QaScreen())),
      _buildMenuCard(context,
          icon: Icons.campaign,
          title: 'Zamanlı Duyurular',
          subtitle: 'Ders saati çağrısı, belli saatte şarkı',
          color: const Color(0xFFE65100),
          onTap: () => go(const AnnouncementsScreen())),
      _buildMenuCard(context,
          icon: Icons.event_note,
          title: 'Ders Saatlerinden Anons',
          subtitle: 'Ders programına göre kendiliğinden çağrı',
          color: const Color(0xFFEF6C00),
          onTap: () => go(const ScheduleLinkScreen())),
      _buildMenuCard(context,
          icon: Icons.emoji_events,
          title: 'Oyunlar',
          subtitle: 'Bilgi yarışması, bilmece, matematik',
          color: const Color(0xFFF9A825),
          onTap: () => go(const GamesScreen())),
      _buildMenuCard(context,
          icon: Icons.celebration,
          title: 'Özel Günler ve Tatiller',
          subtitle: 'Bayram mesajları, anonssuz tatil günleri',
          color: const Color(0xFFC62828),
          onTap: () => go(const DaysScreen())),
      _buildMenuCard(context,
          icon: Icons.waving_hand,
          title: 'Gelen-Giden Selamlama',
          subtitle: 'Ön kamera ve kapı sensörü',
          color: const Color(0xFF00838F),
          onTap: () => go(const PresenceScreen())),
      _buildMenuCard(context,
          icon: Icons.touch_app,
          title: 'Etkileşim ve Ekran',
          subtitle: 'Dokunma, bakış, saat, altyazı, pano, gürültü',
          color: const Color(0xFF5E35B1),
          onTap: () => go(const InteractionScreen())),
      _buildMenuCard(context,
          icon: Icons.cake,
          title: 'Doğum Günleri',
          subtitle: 'Öğrencilerin doğum gününü kutlar',
          color: const Color(0xFFD81B60),
          onTap: () => go(const BirthdaysScreen())),
      _buildMenuCard(context,
          icon: Icons.music_note,
          title: 'Müzik',
          subtitle: 'Okul şarkısı ve diğer şarkılar',
          color: const Color(0xFFAD1457),
          onTap: () => go(const MusicScreen())),
      _buildMenuCard(context,
          icon: Icons.psychology,
          title: 'Yapay Zekâ Sohbeti',
          subtitle: 'Bilgisayarda Ollama modeliyle serbest konuşma',
          color: const Color(0xFF00695C),
          onTap: () => go(const AiChatScreen())),
      _buildMenuCard(context,
          icon: Icons.record_voice_over,
          title: 'Konuşma ve Dinleme',
          subtitle: 'Ad, selam, isimle uyandırma, mikrofon, ses',
          color: const Color(0xFF6A1B9A),
          onTap: () => go(const ConversationScreen())),
      _buildMenuCard(context,
          icon: Icons.tablet_android,
          title: 'Tablet ve Uzaktan Yönetim',
          subtitle: 'Ekran, çalışma saatleri, sabitleme, Wi-Fi paneli',
          color: const Color(0xFF455A64),
          onTap: () => go(const KioskScreen())),
      _buildMenuCard(context,
          icon: Icons.insights,
          title: 'İstatistik ve Öğrenme',
          subtitle: 'Ne soruldu, neyi anlamadı, ona öğret',
          color: const Color(0xFF5D4037),
          onTap: () => go(const StatsScreen())),
      _buildMenuCard(context,
          icon: Icons.import_export,
          title: 'Profil: Yedekle / Yükle',
          subtitle: 'Tüm ayarları dosyaya kaydet veya dosyadan yükle',
          color: const Color(0xFF2E7D32),
          onTap: () => go(const ProfileScreen())),
    ];
  }

  List<Widget> _menuItems(BuildContext context) {
    return [
      _buildMenuCard(
        context,
        icon: Icons.school,
        title: 'Sınıf Yönetimi',
        subtitle: 'Sınıf ekle, düzenle, sil',
        color: const Color(0xFF7B1FA2),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ClassManagementScreen()),
        ),
      ),
      _buildMenuCard(
        context,
        icon: Icons.people,
        title: 'Öğrenci Yönetimi',
        subtitle: 'Öğrenci ekle, düzenle, sil',
        color: const Color(0xFF4CAF50),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const StudentManagementScreen()),
        ),
      ),
      _buildMenuCard(
        context,
        icon: Icons.calendar_today,
        title: 'Ders Programı Yönetimi',
        subtitle: 'Sınıf bazlı haftalık ders programları',
        color: const Color(0xFF2196F3),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ScheduleManagementScreen()),
        ),
      ),
      _buildMenuCard(
        context,
        icon: Icons.category,
        title: 'Ders Kategorileri',
        subtitle: 'Ders adlarını kategorilere göre yönet',
        color: const Color(0xFFE91E63),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SubjectManagementScreen()),
        ),
      ),
      _buildMenuCard(
        context,
        icon: Icons.access_time,
        title: 'Ders Saatleri',
        subtitle: 'Varsayılan ve güne özel ders saatleri',
        color: const Color(0xFF00897B),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const LessonTimeSettingsScreen()),
        ),
      ),
      _buildMenuCard(
        context,
        icon: Icons.settings,
        title: 'Ayarlar',
        subtitle: 'Şifre değiştir ve uygulama ayarları',
        color: const Color(0xFFFF9800),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        ),
      ),
    ];
  }

  Widget _buildMenuCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color, size: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: Colors.grey)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
