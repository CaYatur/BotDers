import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../models/student.dart';
import '../../services/storage_service.dart';

class StudentManagementScreen extends StatefulWidget {
  const StudentManagementScreen({super.key});

  @override
  State<StudentManagementScreen> createState() => _StudentManagementScreenState();
}

class _StudentManagementScreenState extends State<StudentManagementScreen> {
  String? _filterClassId;

  @override
  Widget build(BuildContext context) {
    final storage = context.read<StorageService>();
    final classes = storage.allClasses;
    List<Student> students = storage.allStudents;
    if (_filterClassId != null) {
      students = students.where((s) => s.classId == _filterClassId).toList();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Öğrenci Yönetimi'),
        backgroundColor: const Color(0xFF283593),
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (classes.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Önce bir sınıf oluşturmalısınız')),
            );
            return;
          }
          _showStudentDialog(context);
        },
        backgroundColor: const Color(0xFF4CAF50),
        icon: const Icon(Icons.person_add),
        label: const Text('Yeni Öğrenci'),
      ),
      body: Column(
        children: [
          // Class filter
          if (classes.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              color: Colors.white,
              child: Row(
                children: [
                  const Icon(Icons.filter_list, color: Color(0xFF283593)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String?>(
                      value: _filterClassId,
                      isExpanded: true,
                      underline: const SizedBox(),
                      hint: const Text('Tüm sınıflar'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Tüm sınıflar')),
                        ...classes.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name))),
                      ],
                      onChanged: (v) => setState(() => _filterClassId = v),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: students.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.people_outline, size: 80, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text(
                          classes.isEmpty ? 'Önce sınıf ekleyin' : 'Henüz öğrenci eklenmemiş',
                          style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: students.length,
                    itemBuilder: (context, index) {
                      final student = students[index];
                      final className = storage.getClassName(student.classId);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFF283593),
                            child: Text(
                              student.firstName[0].toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                          title: Text(
                            student.fullName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text('Sınıf: $className'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit, color: Color(0xFF2196F3)),
                                onPressed: () => _showStudentDialog(context, student: student),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, color: Color(0xFFE53935)),
                                onPressed: () => _confirmDelete(context, student),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _showStudentDialog(BuildContext context, {Student? student}) async {
    final isEdit = student != null;
    final storage = context.read<StorageService>();
    final classes = storage.allClasses;
    final firstNameCtrl = TextEditingController(text: student?.firstName ?? '');
    final lastNameCtrl = TextEditingController(text: student?.lastName ?? '');
    String? selectedClassId = student?.classId;
    if (selectedClassId != null && storage.getClassById(selectedClassId) == null) {
      selectedClassId = null;
    }
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Öğrenci Düzenle' : 'Yeni Öğrenci Ekle'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: firstNameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Ad',
                      prefixIcon: const Icon(Icons.person),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => v == null || v.trim().isEmpty ? 'Ad gerekli' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: lastNameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Soyad',
                      prefixIcon: const Icon(Icons.person_outline),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => v == null || v.trim().isEmpty ? 'Soyad gerekli' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedClassId,
                    decoration: InputDecoration(
                      labelText: 'Sınıf',
                      prefixIcon: const Icon(Icons.school),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: classes.map((c) {
                      return DropdownMenuItem<String>(value: c.id, child: Text(c.name));
                    }).toList(),
                    onChanged: (v) => setDialogState(() => selectedClassId = v),
                    validator: (v) => v == null || v.isEmpty ? 'Sınıf seçin' : null,
                    hint: const Text('Sınıf seçin'),
                  ),
                ],
              ),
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
                backgroundColor: const Color(0xFF283593),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(isEdit ? 'Güncelle' : 'Ekle'),
            ),
          ],
        ),
      ),
    );

    if (result == true && selectedClassId != null) {
      if (isEdit) {
        student.firstName = firstNameCtrl.text.trim();
        student.lastName = lastNameCtrl.text.trim();
        student.classId = selectedClassId!;
        await storage.updateStudent(student);
      } else {
        final newStudent = Student(
          id: const Uuid().v4(),
          firstName: firstNameCtrl.text.trim(),
          lastName: lastNameCtrl.text.trim(),
          classId: selectedClassId!,
        );
        await storage.addStudent(newStudent);
      }
      setState(() {});
    }
  }

  Future<void> _confirmDelete(BuildContext context, Student student) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Öğrenci Sil'),
        content: Text('${student.fullName} adlı öğrenciyi silmek istediğinize emin misiniz?'),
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
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      await storage.deleteStudent(student.id);
      setState(() {});
    }
  }
}
