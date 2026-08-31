import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/storage_service.dart';

class SubjectManagementScreen extends StatefulWidget {
  const SubjectManagementScreen({super.key});

  @override
  State<SubjectManagementScreen> createState() => _SubjectManagementScreenState();
}

class _SubjectManagementScreenState extends State<SubjectManagementScreen> {
  @override
  Widget build(BuildContext context) {
    final storage = context.read<StorageService>();
    final categories = storage.subjectCategories;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Ders Kategorileri'),
        backgroundColor: const Color(0xFF283593),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Yeni Kategori',
            onPressed: () => _showAddCategoryDialog(context),
          ),
        ],
      ),
      body: categories.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.category, size: 80, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  const Text('Henüz kategori yok', style: TextStyle(fontSize: 16, color: Colors.grey)),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () => _showAddCategoryDialog(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Kategori Ekle'),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: categories.length,
              itemBuilder: (context, index) => _buildCategoryCard(storage, categories[index]),
            ),
    );
  }

  Widget _buildCategoryCard(StorageService storage, String category) {
    final subjects = storage.getSubjectsForCategory(category);
    final colors = [
      const Color(0xFFE53935), const Color(0xFF1E88E5), const Color(0xFF43A047),
      const Color(0xFFFB8C00), const Color(0xFF8E24AA), const Color(0xFF00ACC1),
    ];
    final color = colors[category.hashCode.abs() % colors.length];

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      child: ExpansionTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.category, color: color),
        ),
        title: Text(category, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        subtitle: Text('${subjects.length} ders', style: const TextStyle(color: Colors.grey)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit, size: 20, color: Color(0xFF2196F3)),
              onPressed: () => _showRenameCategoryDialog(context, category),
            ),
            IconButton(
              icon: const Icon(Icons.delete, size: 20, color: Color(0xFFE53935)),
              onPressed: () => _confirmDeleteCategory(context, category),
            ),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...subjects.map((s) => Chip(
                      label: Text(s),
                      deleteIcon: const Icon(Icons.close, size: 18),
                      onDeleted: () async {
                        await storage.removeSubjectFromCategory(category, s);
                        setState(() {});
                      },
                      backgroundColor: color.withOpacity(0.1),
                      side: BorderSide(color: color.withOpacity(0.3)),
                    )),
                ActionChip(
                  label: const Text('+ Ders Ekle'),
                  onPressed: () => _showAddSubjectDialog(context, category),
                  backgroundColor: Colors.grey[200],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddCategoryDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yeni Kategori'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Kategori Adı',
            hintText: 'Örn: Seçmeli Dersler',
            prefixIcon: const Icon(Icons.category),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF283593),
              foregroundColor: Colors.white,
            ),
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
    if (result == true) {
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      await storage.addSubjectCategory(ctrl.text.trim());
      setState(() {});
    }
  }

  Future<void> _showAddSubjectDialog(BuildContext context, String category) async {
    final ctrl = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$category - Ders Ekle'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Ders Adı',
            hintText: 'Örn: Matematik',
            prefixIcon: const Icon(Icons.book),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF283593),
              foregroundColor: Colors.white,
            ),
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
    if (result == true) {
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      await storage.addSubjectToCategory(category, ctrl.text.trim());
      setState(() {});
    }
  }

  Future<void> _showRenameCategoryDialog(BuildContext context, String oldName) async {
    final ctrl = TextEditingController(text: oldName);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kategori Adını Değiştir'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Yeni Kategori Adı',
            prefixIcon: const Icon(Icons.edit),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF283593),
              foregroundColor: Colors.white,
            ),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    if (result == true && ctrl.text.trim() != oldName) {
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      await storage.renameSubjectCategory(oldName, ctrl.text.trim());
      setState(() {});
    }
  }

  Future<void> _confirmDeleteCategory(BuildContext context, String category) async {
    final storage = context.read<StorageService>();
    final subjects = storage.getSubjectsForCategory(category);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kategori Sil'),
        content: Text('"$category" kategorisi ve ${subjects.length} ders silinecek. Emin misiniz?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (result == true) {
      await storage.removeSubjectCategory(category);
      setState(() {});
    }
  }
}
