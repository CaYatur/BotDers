import 'package:flutter/material.dart';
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
                  const Text(
                    'Hoş Geldiniz!',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF1A237E)),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Öğrenci ve ders programı yönetimi',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                  const SizedBox(height: 30),
                  if (isWide)
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: _menuItems(context).map((item) =>
                        SizedBox(
                          width: (constraints.maxWidth - 56) / 2,
                          child: item,
                        ),
                      ).toList(),
                    )
                  else
                    ..._menuItems(context).map((item) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: item,
                    )),
                ],
              ),
            ),
          );
        },
      ),
    );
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
