import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../models/school_class.dart';
import '../../services/storage_service.dart';

class ClassManagementScreen extends StatefulWidget {
  const ClassManagementScreen({super.key});

  @override
  State<ClassManagementScreen> createState() => _ClassManagementScreenState();
}

class _ClassManagementScreenState extends State<ClassManagementScreen> {
  @override
  Widget build(BuildContext context) {
    final storage = context.read<StorageService>();
    final classes = storage.allClasses;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Sınıf Yönetimi'),
        backgroundColor: const Color(0xFF283593),
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showClassDialog(context),
        backgroundColor: const Color(0xFF7B1FA2),
        icon: const Icon(Icons.add),
        label: const Text('Yeni Sınıf'),
      ),
      body: classes.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.school_outlined, size: 80, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    'Henüz sınıf eklenmemiş',
                    style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Yeni sınıf eklemek için + butonuna basın',
                    style: TextStyle(color: Colors.grey[500]),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: classes.length,
              itemBuilder: (context, index) {
                final cls = classes[index];
                final studentCount = storage.getStudentsByClass(cls.id).length;
                final scheduleCount = storage.getSchedulesForClass(cls.id).length;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: const Color(0xFF7B1FA2).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Icon(Icons.school, color: Color(0xFF7B1FA2), size: 28),
                      ),
                    ),
                    title: Text(
                      cls.name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    subtitle: Text('$studentCount öğrenci • $scheduleCount ders'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit, color: Color(0xFF2196F3)),
                          onPressed: () => _showClassDialog(context, schoolClass: cls),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete, color: Color(0xFFE53935)),
                          onPressed: () => _confirmDelete(context, cls),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _showClassDialog(BuildContext context, {SchoolClass? schoolClass}) async {
    final isEdit = schoolClass != null;
    final nameCtrl = TextEditingController(text: schoolClass?.name ?? '');
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEdit ? 'Sınıf Düzenle' : 'Yeni Sınıf Ekle'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Sınıf Adı (ör: 5-A, 3-B)',
                  prefixIcon: const Icon(Icons.school),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                textCapitalization: TextCapitalization.characters,
                validator: (v) => v == null || v.trim().isEmpty ? 'Sınıf adı gerekli' : null,
                autofocus: true,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7B1FA2),
              foregroundColor: Colors.white,
            ),
            child: Text(isEdit ? 'Güncelle' : 'Ekle'),
          ),
        ],
      ),
    );

    if (result == true) {
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      if (isEdit) {
        schoolClass.name = nameCtrl.text.trim();
        await storage.updateClass(schoolClass);
      } else {
        final newClass = SchoolClass(
          id: const Uuid().v4(),
          name: nameCtrl.text.trim(),
        );
        await storage.addClass(newClass);
      }
      setState(() {});
    }
  }

  Future<void> _confirmDelete(BuildContext context, SchoolClass cls) async {
    final storage = context.read<StorageService>();
    final studentCount = storage.getStudentsByClass(cls.id).length;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sınıf Sil'),
        content: Text(
          '${cls.name} sınıfını silmek istediğinize emin misiniz?\n'
          '${studentCount > 0 ? '$studentCount öğrenci bu sınıftan çıkarılacak.\n' : ''}'
          'Sınıfa ait tüm ders programı silinecek.',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE53935), foregroundColor: Colors.white),
            child: const Text('Sil'),
          ),
        ],
      ),
    );

    if (result == true) {
      await storage.deleteClass(cls.id);
      setState(() {});
    }
  }
}
