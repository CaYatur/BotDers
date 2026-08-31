import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/storage_service.dart';

class LessonTimeSettingsScreen extends StatefulWidget {
  const LessonTimeSettingsScreen({super.key});

  @override
  State<LessonTimeSettingsScreen> createState() => _LessonTimeSettingsScreenState();
}

class _LessonTimeSettingsScreenState extends State<LessonTimeSettingsScreen> {
  static const List<String> _dayNames = [
    'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'
  ];

  int _lessonDuration = 40; // minutes
  int _breakDuration = 10; // minutes
  int _lunchBreakAfterLesson = 4; // lunch break after 4th lesson
  int _lunchBreakDuration = 60; // minutes

  @override
  void initState() {
    super.initState();
    final storage = context.read<StorageService>();
    _lessonDuration = storage.getLessonDuration();
    _breakDuration = storage.getBreakDuration();
    _lunchBreakAfterLesson = storage.getLunchBreakAfterLesson();
    _lunchBreakDuration = storage.getLunchBreakDuration();
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.read<StorageService>();
    final activeDays = storage.activeDays;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Ders Saatleri Ayarları'),
        backgroundColor: const Color(0xFF283593),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Active days
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Aktif Günler',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: List.generate(7, (i) {
                      final day = i + 1;
                      final isActive = activeDays.contains(day);
                      return FilterChip(
                        label: Text(_dayNames[i]),
                        selected: isActive,
                        selectedColor: const Color(0xFF283593).withOpacity(0.2),
                        checkmarkColor: const Color(0xFF283593),
                        onSelected: (selected) async {
                          final newDays = List<int>.from(activeDays);
                          if (selected) {
                            newDays.add(day);
                            newDays.sort();
                          } else {
                            newDays.remove(day);
                          }
                          await storage.setActiveDays(newDays);
                          setState(() {});
                        },
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Duration settings
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Süre Ayarları',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('Bu ayarlar "Otomatik Oluştur" ile ders saatlerini hesaplar.',
                      style: TextStyle(color: Colors.grey, fontSize: 12)),
                  const SizedBox(height: 12),
                  _buildDurationRow('Ders süresi', _lessonDuration, 'dk', (v) async {
                    setState(() => _lessonDuration = v);
                    await storage.setLessonDuration(v);
                  }),
                  _buildDurationRow('Teneffüs süresi', _breakDuration, 'dk', (v) async {
                    setState(() => _breakDuration = v);
                    await storage.setBreakDuration(v);
                  }),
                  _buildDurationRow('Öğle arası (ders sonrası)', _lunchBreakAfterLesson, '. ders', (v) async {
                    setState(() => _lunchBreakAfterLesson = v);
                    await storage.setLunchBreakAfterLesson(v);
                  }),
                  _buildDurationRow('Öğle arası süresi', _lunchBreakDuration, 'dk', (v) async {
                    setState(() => _lunchBreakDuration = v);
                    await storage.setLunchBreakDuration(v);
                  }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Default lesson times
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Varsayılan Ders Saatleri',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton.icon(
                            onPressed: () => _autoGenerateLessonTimes(context, isDefault: true),
                            icon: const Icon(Icons.auto_fix_high, size: 18),
                            label: const Text('Otomatik'),
                            style: TextButton.styleFrom(foregroundColor: const Color(0xFF4CAF50)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit, color: Color(0xFF2196F3)),
                            onPressed: () => _editLessonTimes(context, isDefault: true),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...storage.defaultLessonTimes.asMap().entries.map((e) {
                    final parts = e.value.split('-');
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 30,
                            child: Text('${e.key + 1}.',
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          Text('${parts[0]} - ${parts.length > 1 ? parts[1] : "?"}'),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Per-day overrides
          const Text('Güne Özel Ders Saatleri',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text('Bir güne özel farklı ders saatleri tanımlamak için dokunun.',
              style: TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(height: 8),

          ...activeDays.map((day) {
            final hasOverride = storage.hasDayOverride(day);
            final times = storage.getLessonTimesForDay(day);
            return Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: hasOverride
                        ? const Color(0xFFFF9800).withOpacity(0.15)
                        : const Color(0xFF4CAF50).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(
                      _dayNames[day - 1].substring(0, 3),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: hasOverride ? const Color(0xFFFF9800) : const Color(0xFF4CAF50),
                      ),
                    ),
                  ),
                ),
                title: Text(_dayNames[day - 1]),
                subtitle: Text(
                  hasOverride
                      ? '${times.length} ders (özel)'
                      : '${times.length} ders (varsayılan)',
                  style: TextStyle(
                    color: hasOverride ? const Color(0xFFFF9800) : Colors.grey,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasOverride)
                      IconButton(
                        icon: const Icon(Icons.restore, color: Colors.grey),
                        tooltip: 'Varsayılana dön',
                        onPressed: () async {
                          await storage.clearLessonTimesForDay(day);
                          setState(() {});
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.edit, color: Color(0xFF2196F3)),
                      onPressed: () => _editLessonTimes(context, dayOfWeek: day),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDurationRow(String label, int value, String suffix, Function(int) onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline, size: 20),
            onPressed: value > 1 ? () => onChanged(value - 5 > 0 ? value - 5 : 1) : null,
          ),
          SizedBox(
            width: 50,
            child: Text('$value $suffix',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline, size: 20),
            onPressed: () => onChanged(value + 5),
          ),
        ],
      ),
    );
  }

  Future<void> _autoGenerateLessonTimes(BuildContext context,
      {bool isDefault = false, int? dayOfWeek}) async {
    final storage = context.read<StorageService>();

    final countController = TextEditingController(text: '8');
    final startTimeController = TextEditingController(text: '08:30');

    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Otomatik Ders Saatleri'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Ders: ${_lessonDuration}dk, Teneffüs: ${_breakDuration}dk\n'
              'Öğle arası: $_lunchBreakAfterLesson. ders sonrası ${_lunchBreakDuration}dk',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: startTimeController,
              decoration: InputDecoration(
                labelText: 'Başlangıç saati',
                hintText: '08:30',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: countController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Ders sayısı',
                hintText: '8',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          ElevatedButton(
            onPressed: () {
              final count = int.tryParse(countController.text) ?? 8;
              Navigator.pop(ctx, count);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF283593),
              foregroundColor: Colors.white,
            ),
            child: const Text('Oluştur'),
          ),
        ],
      ),
    );

    if (result == null) return;

    final startParts = startTimeController.text.split(':');
    if (startParts.length != 2) return;
    int hour = int.tryParse(startParts[0]) ?? 8;
    int minute = int.tryParse(startParts[1]) ?? 30;

    final times = <String>[];
    for (int i = 0; i < result; i++) {
      final startH = hour.toString().padLeft(2, '0');
      final startM = minute.toString().padLeft(2, '0');

      // Add lesson duration
      minute += _lessonDuration;
      while (minute >= 60) { hour++; minute -= 60; }

      final endH = hour.toString().padLeft(2, '0');
      final endM = minute.toString().padLeft(2, '0');
      times.add('$startH:$startM-$endH:$endM');

      // Add break
      if (i == _lunchBreakAfterLesson - 1) {
        minute += _lunchBreakDuration; // lunch break
      } else {
        minute += _breakDuration; // regular break
      }
      while (minute >= 60) { hour++; minute -= 60; }
    }

    if (isDefault) {
      await storage.setDefaultLessonTimes(times);
    } else if (dayOfWeek != null) {
      await storage.setLessonTimesForDay(dayOfWeek, times);
    }
    setState(() {});
  }

  Future<void> _editLessonTimes(BuildContext context,
      {bool isDefault = false, int? dayOfWeek}) async {
    final storage = context.read<StorageService>();
    final currentTimes = isDefault
        ? storage.defaultLessonTimes
        : storage.getLessonTimesForDay(dayOfWeek!);

    final controllers = currentTimes
        .map((t) => TextEditingController(text: t))
        .toList();

    final title = isDefault
        ? 'Varsayılan Ders Saatleri'
        : '${_dayNames[dayOfWeek! - 1]} Ders Saatleri';

    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Format: SS:DD-SS:DD (ör: 08:30-09:15)',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(controllers.length, (i) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 30,
                            child: Text('${i + 1}.',
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          Expanded(
                            child: TextFormField(
                              controller: controllers[i],
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8)),
                                hintText: '08:30-09:15',
                              ),
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline,
                                color: Colors.red, size: 20),
                            onPressed: () {
                              setDialogState(() {
                                controllers.removeAt(i);
                              });
                            },
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () {
                      setDialogState(() {
                        controllers.add(TextEditingController(text: ''));
                      });
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Ders Saati Ekle'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
            ElevatedButton(
              onPressed: () {
                final times = controllers
                    .map((c) => c.text.trim())
                    .where((t) => t.isNotEmpty && t.contains('-'))
                    .toList();
                Navigator.pop(ctx, times);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF283593),
                foregroundColor: Colors.white,
              ),
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );

    if (result != null && result.isNotEmpty) {
      if (isDefault) {
        await storage.setDefaultLessonTimes(result);
      } else {
        await storage.setLessonTimesForDay(dayOfWeek!, result);
      }
      setState(() {});
    }
  }
}
