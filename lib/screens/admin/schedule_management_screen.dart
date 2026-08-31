import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../models/school_class.dart';
import '../../models/schedule_entry.dart';
import '../../services/storage_service.dart';

class ScheduleManagementScreen extends StatefulWidget {
  const ScheduleManagementScreen({super.key});

  @override
  State<ScheduleManagementScreen> createState() => _ScheduleManagementScreenState();
}

class _ScheduleManagementScreenState extends State<ScheduleManagementScreen>
    with TickerProviderStateMixin {
  SchoolClass? _selectedClass;
  int _selectedDay = 1;
  bool _isTableView = true;

  static const List<String> _dayNames = [
    'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'
  ];

  late TabController _tabController;
  late List<int> _activeDays;

  @override
  void initState() {
    super.initState();
    // Will be properly set in didChangeDependencies
    _activeDays = [1, 2, 3, 4, 5];
    _tabController = TabController(length: _activeDays.length, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && _tabController.index < _activeDays.length) {
        setState(() => _selectedDay = _activeDays[_tabController.index]);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final storage = context.read<StorageService>();
    final newActiveDays = storage.activeDays;
    if (newActiveDays.length != _activeDays.length) {
      _activeDays = newActiveDays;
      _tabController.dispose();
      _tabController = TabController(length: _activeDays.length, vsync: this);
      _tabController.addListener(() {
        if (!_tabController.indexIsChanging && _tabController.index < _activeDays.length) {
          setState(() => _selectedDay = _activeDays[_tabController.index]);
        }
      });
      if (_activeDays.isNotEmpty) _selectedDay = _activeDays.first;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storage = context.read<StorageService>();
    final classes = storage.allClasses;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Ders Programı Yönetimi'),
        backgroundColor: const Color(0xFF283593),
        foregroundColor: Colors.white,
        actions: _selectedClass != null
            ? [
                IconButton(
                  icon: Icon(_isTableView ? Icons.view_list : Icons.table_chart),
                  tooltip: _isTableView ? 'Liste Görünümü' : 'Tablo Görünümü',
                  onPressed: () => setState(() => _isTableView = !_isTableView),
                ),
                IconButton(
                  icon: const Icon(Icons.content_paste),
                  tooltip: 'Yapıştır / Toplu Ekle',
                  onPressed: () => _showBulkPasteDialog(context),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_sweep),
                  tooltip: 'Günün Derslerini Sil',
                  onPressed: () => _confirmDeleteDay(context),
                ),
              ]
            : null,
        bottom: _selectedClass != null && !_isTableView
            ? TabBar(
                controller: _tabController,
                isScrollable: true,
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                tabs: _activeDays.map((d) => Tab(text: _dayNames[d - 1])).toList(),
              )
            : null,
      ),
      floatingActionButton: _selectedClass != null
          ? FloatingActionButton.extended(
              onPressed: () => _showScheduleDialog(context),
              backgroundColor: const Color(0xFF2196F3),
              icon: const Icon(Icons.add),
              label: const Text('Ders Ekle'),
            )
          : null,
      body: Column(
        children: [
          // Class selector
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: DropdownButtonFormField<SchoolClass>(
              value: _selectedClass,
              decoration: InputDecoration(
                labelText: 'Sınıf Seç',
                prefixIcon: const Icon(Icons.school),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: classes.map((c) {
                return DropdownMenuItem<SchoolClass>(value: c, child: Text(c.name));
              }).toList(),
              onChanged: (cls) {
                setState(() => _selectedClass = cls);
              },
              hint: const Text('Bir sınıf seçin'),
              isExpanded: true,
            ),
          ),

          if (_selectedClass == null)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.calendar_today, size: 80, color: Colors.grey[400]),
                    const SizedBox(height: 16),
                    Text(
                      classes.isEmpty
                          ? 'Önce sınıf ekleyin'
                          : 'Ders programını görmek için sınıf seçin',
                      style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(child: _isTableView ? _buildTableView(storage) : _buildScheduleList(storage)),
        ],
      ),
    );
  }

  Widget _buildScheduleList(StorageService storage) {
    final entries = storage.getSchedulesForClassAndDay(_selectedClass!.id, _selectedDay);

    if (entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.event_busy, size: 60, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              '${_dayNames[_selectedDay - 1]} günü ders yok',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => _showBulkPasteDialog(context),
              icon: const Icon(Icons.content_paste),
              label: const Text('Toplu Yapıştır'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7B1FA2),
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => _quickFillDay(context),
              icon: const Icon(Icons.flash_on),
              label: const Text('Hızlı Doldur'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2196F3),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        return Card(
          key: ValueKey(entry.id),
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: _getSubjectColor(entry.subject).withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: _getSubjectColor(entry.subject),
                  ),
                ),
              ),
            ),
            title: Text(
              entry.subject,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            subtitle: Text(
              '${entry.startTime} - ${entry.endTime}',
              style: const TextStyle(fontSize: 14),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit, color: Color(0xFF2196F3)),
                  onPressed: () => _showScheduleDialog(context, entry: entry),
                ),
                IconButton(
                  icon: const Icon(Icons.delete, color: Color(0xFFE53935)),
                  onPressed: () => _confirmDeleteEntry(context, entry),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _getSubjectColor(String subject) {
    final colors = [
      const Color(0xFFE53935),
      const Color(0xFF1E88E5),
      const Color(0xFF43A047),
      const Color(0xFFFB8C00),
      const Color(0xFF8E24AA),
      const Color(0xFF00ACC1),
      const Color(0xFF3949AB),
    ];
    return colors[subject.hashCode.abs() % colors.length];
  }

  // ======== Table View (weekly grid) ========
  Widget _buildTableView(StorageService storage) {
    final lessonTimes = storage.getLessonTimesForDay(_selectedDay);
    final maxSlots = lessonTimes.isNotEmpty ? lessonTimes.length : 8;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Table(
            border: TableBorder.all(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(8)),
            defaultColumnWidth: const FixedColumnWidth(120),
            columnWidths: const {0: FixedColumnWidth(80)},
            children: [
              // Header row with day names
              TableRow(
                decoration: BoxDecoration(
                  color: const Color(0xFF283593),
                  borderRadius: BorderRadius.circular(8),
                ),
                children: [
                  _tableHeaderCell('Saat'),
                  ..._activeDays.map((d) => _tableHeaderCell(_dayNames[d - 1].substring(0, 3))),
                ],
              ),
              // Data rows for each time slot
              ...List.generate(maxSlots, (slotIndex) {
                final timeLabel = slotIndex < lessonTimes.length
                    ? lessonTimes[slotIndex].replaceAll('-', '\n')
                    : '${slotIndex + 1}. ders';
                return TableRow(
                  decoration: BoxDecoration(
                    color: slotIndex.isEven ? Colors.white : Colors.grey.shade50,
                  ),
                  children: [
                    _tableTimeCell(timeLabel),
                    ..._activeDays.map((day) {
                      final entries = storage.getSchedulesForClassAndDay(_selectedClass!.id, day);
                      final entry = slotIndex < entries.length ? entries[slotIndex] : null;
                      return _tableSubjectCell(entry, day: day, slotIndex: slotIndex);
                    }),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tableHeaderCell(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      alignment: Alignment.center,
      child: Text(text,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
    );
  }

  Widget _tableTimeCell(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      alignment: Alignment.center,
      child: Text(text,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          textAlign: TextAlign.center),
    );
  }

  Widget _tableSubjectCell(ScheduleEntry? entry, {int? day, int? slotIndex}) {
    if (entry == null) {
      return GestureDetector(
        onTap: day != null && slotIndex != null
            ? () => _showScheduleDialogForSlot(context, day, slotIndex)
            : null,
        child: Container(
          padding: const EdgeInsets.all(8),
          alignment: Alignment.center,
          child: const Icon(Icons.add_circle_outline, color: Colors.grey, size: 18),
        ),
      );
    }
    final color = _getSubjectColor(entry.subject);
    return GestureDetector(
      onTap: () => _showScheduleDialog(context, entry: entry),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            entry.subject,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color),
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
          ),
        ),
      ),
    );
  }

  // ======== Add entry for a specific table slot ========
  Future<void> _showScheduleDialogForSlot(BuildContext context, int day, int slotIndex) async {
    final storage = context.read<StorageService>();
    final lessonTimes = storage.getLessonTimesForDay(day);
    final timeRange = slotIndex < lessonTimes.length ? lessonTimes[slotIndex] : null;

    TimeOfDay startTime;
    TimeOfDay endTime;
    if (timeRange != null) {
      final parts = timeRange.split('-');
      startTime = TimeOfDay(
        hour: int.parse(parts[0].split(':')[0]),
        minute: int.parse(parts[0].split(':')[1]),
      );
      endTime = TimeOfDay(
        hour: int.parse(parts[1].split(':')[0]),
        minute: int.parse(parts[1].split(':')[1]),
      );
    } else {
      startTime = const TimeOfDay(hour: 8, minute: 30);
      endTime = const TimeOfDay(hour: 9, minute: 15);
    }

    final subjectCtrl = TextEditingController();
    final commonSubjects = storage.allSubjects;
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${_dayNames[day - 1]} - ${slotIndex + 1}. Ders'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Hızlı Seçim:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: commonSubjects.map((s) {
                      final isSelected = subjectCtrl.text == s;
                      return ChoiceChip(
                        label: Text(s, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : null)),
                        selected: isSelected,
                        selectedColor: const Color(0xFF283593),
                        onSelected: (selected) {
                          setDialogState(() => subjectCtrl.text = selected ? s : '');
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: subjectCtrl,
                    decoration: InputDecoration(
                      labelText: 'Ders Adı',
                      prefixIcon: const Icon(Icons.book),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Ders adı gerekli' : null,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Saat: ${_formatTime(startTime)} - ${_formatTime(endTime)}',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF283593),
                foregroundColor: Colors.white,
              ),
              child: const Text('Ekle'),
            ),
          ],
        ),
      ),
    );

    if (result == true) {
      final newEntry = ScheduleEntry(
        id: const Uuid().v4(),
        classId: _selectedClass!.id,
        dayOfWeek: day,
        startTime: _formatTime(startTime),
        endTime: _formatTime(endTime),
        subject: subjectCtrl.text.trim(),
        orderIndex: slotIndex,
      );
      await storage.addScheduleEntry(newEntry);
      setState(() {});
    }
  }

  // ======== Single entry add/edit ========
  Future<void> _showScheduleDialog(BuildContext context, {ScheduleEntry? entry}) async {
    final isEdit = entry != null;
    final subjectCtrl = TextEditingController(text: entry?.subject ?? '');
    TimeOfDay startTime = entry != null
        ? TimeOfDay(
            hour: int.parse(entry.startTime.split(':')[0]),
            minute: int.parse(entry.startTime.split(':')[1]))
        : const TimeOfDay(hour: 8, minute: 30);
    TimeOfDay endTime = entry != null
        ? TimeOfDay(
            hour: int.parse(entry.endTime.split(':')[0]),
            minute: int.parse(entry.endTime.split(':')[1]))
        : const TimeOfDay(hour: 9, minute: 15);

    final storage = context.read<StorageService>();
    final commonSubjects = storage.allSubjects;

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Ders Düzenle' : 'Yeni Ders Ekle'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Hızlı Seçim:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: commonSubjects.map((s) {
                      final isSelected = subjectCtrl.text == s;
                      return ChoiceChip(
                        label: Text(s,
                            style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : null)),
                        selected: isSelected,
                        selectedColor: const Color(0xFF283593),
                        onSelected: (selected) {
                          setDialogState(() => subjectCtrl.text = selected ? s : '');
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: subjectCtrl,
                    decoration: InputDecoration(
                      labelText: 'Ders Adı',
                      prefixIcon: const Icon(Icons.book),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Ders adı gerekli' : null,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final picked = await showTimePicker(context: ctx, initialTime: startTime);
                            if (picked != null) setDialogState(() => startTime = picked);
                          },
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: 'Başlangıç',
                              prefixIcon: const Icon(Icons.access_time),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text(_formatTime(startTime)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final picked = await showTimePicker(context: ctx, initialTime: endTime);
                            if (picked != null) setDialogState(() => endTime = picked);
                          },
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: 'Bitiş',
                              prefixIcon: const Icon(Icons.access_time),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text(_formatTime(endTime)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF283593),
                foregroundColor: Colors.white,
              ),
              child: Text(isEdit ? 'Güncelle' : 'Ekle'),
            ),
          ],
        ),
      ),
    );

    if (result == true) {
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      if (isEdit) {
        entry.subject = subjectCtrl.text.trim();
        entry.startTime = _formatTime(startTime);
        entry.endTime = _formatTime(endTime);
        await storage.updateScheduleEntry(entry);
      } else {
        final newEntry = ScheduleEntry(
          id: const Uuid().v4(),
          classId: _selectedClass!.id,
          dayOfWeek: _selectedDay,
          startTime: _formatTime(startTime),
          endTime: _formatTime(endTime),
          subject: subjectCtrl.text.trim(),
          orderIndex: storage.getSchedulesForClassAndDay(_selectedClass!.id, _selectedDay).length,
        );
        await storage.addScheduleEntry(newEntry);
      }
      setState(() {});
    }
  }

  // ======== Quick Fill Day ========
  Future<void> _quickFillDay(BuildContext context) async {
    final storage = context.read<StorageService>();
    final lessonTimes = storage.getLessonTimesForDay(_selectedDay);
    final slotCount = lessonTimes.length;
    final List<TextEditingController> controllers =
        List.generate(slotCount, (_) => TextEditingController());

    final commonSubjects = storage.allSubjects;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${_dayNames[_selectedDay - 1]} - Hızlı Doldur'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Her ders saati için ders adını yazın veya seçin.\nBoş bırakılan saatler eklenmez.',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(slotCount, (i) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 90,
                            child: Text(
                              lessonTimes[i],
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Autocomplete<String>(
                              optionsBuilder: (textEditingValue) {
                                if (textEditingValue.text.isEmpty) return commonSubjects;
                                return commonSubjects.where((s) =>
                                    s.toLowerCase().contains(textEditingValue.text.toLowerCase()));
                              },
                              onSelected: (selection) {
                                controllers[i].text = selection;
                              },
                              fieldViewBuilder: (ctx, textCtrl, focusNode, onFieldSubmitted) {
                                // Sync with our controller
                                textCtrl.text = controllers[i].text;
                                textCtrl.addListener(() => controllers[i].text = textCtrl.text);
                                return TextFormField(
                                  controller: textCtrl,
                                  focusNode: focusNode,
                                  decoration: InputDecoration(
                                    hintText: '${i + 1}. ders',
                                    isDense: true,
                                    contentPadding:
                                        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8)),
                                  ),
                                  style: const TextStyle(fontSize: 14),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2196F3),
                foregroundColor: Colors.white,
              ),
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );

    if (result == true) {
      final entries = <ScheduleEntry>[];
      for (int i = 0; i < slotCount; i++) {
        final subject = controllers[i].text.trim();
        if (subject.isNotEmpty) {
          final times = lessonTimes[i].split('-');
          entries.add(ScheduleEntry(
            id: const Uuid().v4(),
            classId: _selectedClass!.id,
            dayOfWeek: _selectedDay,
            startTime: times[0],
            endTime: times[1],
            subject: subject,
            orderIndex: i,
          ));
        }
      }
      if (entries.isNotEmpty) {
        // Delete existing entries for this day first
        await storage.deleteSchedulesForClassAndDay(_selectedClass!.id, _selectedDay);
        await storage.bulkAddScheduleEntries(entries);
        setState(() {});
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${entries.length} ders eklendi')),
          );
        }
      }
    }
  }

  // ======== Bulk Paste ========
  Future<void> _showBulkPasteDialog(BuildContext context) async {
    final pasteCtrl = TextEditingController();
    int targetDay = _selectedDay;
    bool replaceExisting = true;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Toplu Ders Programı Yapıştır'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<int>(
                    value: targetDay,
                    decoration: InputDecoration(
                      labelText: 'Gün',
                      prefixIcon: const Icon(Icons.calendar_today),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: _activeDays.map((d) {
                      return DropdownMenuItem(value: d, child: Text(_dayNames[d - 1]));
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => targetDay = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('Mevcut dersleri sil', style: TextStyle(fontSize: 14)),
                    value: replaceExisting,
                    onChanged: (v) => setDialogState(() => replaceExisting = v),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Desteklenen formatlar:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      '• Her satırda bir ders adı:\n'
                      '  Matematik\n'
                      '  Türkçe\n'
                      '  Fen Bilimleri\n\n'
                      '• Saat ile birlikte:\n'
                      '  08:30-09:15 Matematik\n'
                      '  09:25-10:10 Türkçe\n\n'
                      '• Tablo (TAB ile ayrılmış):\n'
                      '  1  08:30  09:15  Matematik\n'
                      '  2  09:25  10:10  Türkçe',
                      style: TextStyle(fontSize: 11, fontFamily: 'monospace'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: pasteCtrl,
                    maxLines: 10,
                    decoration: InputDecoration(
                      hintText: 'Ders programını buraya yapıştırın...',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                          if (data?.text != null) {
                            setDialogState(() => pasteCtrl.text = data!.text!);
                          }
                        },
                        icon: const Icon(Icons.content_paste, size: 18),
                        label: const Text('Panodan Yapıştır', style: TextStyle(fontSize: 13)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            ElevatedButton(
              onPressed: () {
                if (pasteCtrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7B1FA2),
                foregroundColor: Colors.white,
              ),
              child: const Text('Dersleri Ekle'),
            ),
          ],
        ),
      ),
    );

    if (result == true) {
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      final dayTimes = storage.getLessonTimesForDay(targetDay);
      final parsed = _parsePastedSchedule(pasteCtrl.text, dayTimes);
      if (parsed.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Ders programı ayrıştırılamadı')),
          );
        }
        return;
      }

      if (replaceExisting) {
        await storage.deleteSchedulesForClassAndDay(_selectedClass!.id, targetDay);
      }

      final entries = <ScheduleEntry>[];
      for (int i = 0; i < parsed.length; i++) {
        final p = parsed[i];
        entries.add(ScheduleEntry(
          id: const Uuid().v4(),
          classId: _selectedClass!.id,
          dayOfWeek: targetDay,
          startTime: p['start']!,
          endTime: p['end']!,
          subject: p['subject']!,
          orderIndex: i,
        ));
      }
      await storage.bulkAddScheduleEntries(entries);

      // Switch to the target day tab
      final tabIdx = _activeDays.indexOf(targetDay);
      if (tabIdx >= 0) {
        _tabController.animateTo(tabIdx);
      }
      setState(() => _selectedDay = targetDay);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${entries.length} ders eklendi (${_dayNames[targetDay - 1]})')),
        );
      }
    }
  }

  /// Parse pasted text into list of {start, end, subject}
  List<Map<String, String>> _parsePastedSchedule(String text, List<String> lessonTimes) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) return [];

    final results = <Map<String, String>>[];

    // Try format: "08:30-09:15 Matematik" or "08:30 - 09:15 Matematik"
    final timeRangeRegex = RegExp(r'^(\d{1,2}[:.]\d{2})\s*[-–]\s*(\d{1,2}[:.]\d{2})\s+(.+)$');

    // Try format: "1  08:30  09:15  Matematik" (tab or multi-space separated)
    final tableRegex = RegExp(r'^\d+[\s\t]+(\d{1,2}[:.]\d{2})[\s\t]+(\d{1,2}[:.]\d{2})[\s\t]+(.+)$');

    // Try format: "1. ders Matematik" or "1. Matematik"
    final numberedRegex = RegExp(r'^\d+[.\-)\s]+(?:ders\s+)?(.+)$', caseSensitive: false);

    bool hasTimeParsed = false;

    for (final line in lines) {
      // Skip header-like lines
      if (line.toLowerCase().contains('ders saati') ||
          line.toLowerCase().contains('saat') && line.toLowerCase().contains('ders adı')) {
        continue;
      }

      // Try time range format first
      var match = timeRangeRegex.firstMatch(line);
      if (match != null) {
        results.add({
          'start': _normalizeTime(match.group(1)!),
          'end': _normalizeTime(match.group(2)!),
          'subject': match.group(3)!.trim(),
        });
        hasTimeParsed = true;
        continue;
      }

      // Try table format
      match = tableRegex.firstMatch(line);
      if (match != null) {
        results.add({
          'start': _normalizeTime(match.group(1)!),
          'end': _normalizeTime(match.group(2)!),
          'subject': match.group(3)!.trim(),
        });
        hasTimeParsed = true;
        continue;
      }

      // Try numbered format (no times)
      if (!hasTimeParsed) {
        match = numberedRegex.firstMatch(line);
        if (match != null) {
          final idx = results.length;
          final times = idx < lessonTimes.length ? lessonTimes[idx].split('-') : ['08:30', '09:15'];
          results.add({
            'start': times[0],
            'end': times[1],
            'subject': match.group(1)!.trim(),
          });
          continue;
        }
      }

      // Fallback: just a subject name per line
      if (!hasTimeParsed && line.isNotEmpty && !RegExp(r'^\d+$').hasMatch(line)) {
        final idx = results.length;
        final times = idx < lessonTimes.length ? lessonTimes[idx].split('-') : ['08:30', '09:15'];
        results.add({
          'start': times[0],
          'end': times[1],
          'subject': line,
        });
      }
    }

    return results;
  }

  String _normalizeTime(String t) {
    return t.replaceAll('.', ':').padLeft(5, '0');
  }

  // ======== Delete helpers ========
  Future<void> _confirmDeleteDay(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Günün Derslerini Sil'),
        content: Text(
          '${_dayNames[_selectedDay - 1]} gününe ait tüm dersleri silmek istediğinize emin misiniz?',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE53935), foregroundColor: Colors.white),
            child: const Text('Sil'),
          ),
        ],
      ),
    );

    if (result == true) {
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      await storage.deleteSchedulesForClassAndDay(_selectedClass!.id, _selectedDay);
      setState(() {});
    }
  }

  Future<void> _confirmDeleteEntry(BuildContext context, ScheduleEntry entry) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ders Sil'),
        content: Text('${entry.subject} dersini silmek istediğinize emin misiniz?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE53935), foregroundColor: Colors.white),
            child: const Text('Sil'),
          ),
        ],
      ),
    );

    if (result == true) {
      if (!context.mounted) return;
      final storage = context.read<StorageService>();
      await storage.deleteScheduleEntry(entry.id);
      setState(() {});
    }
  }

  String _formatTime(TimeOfDay time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}
