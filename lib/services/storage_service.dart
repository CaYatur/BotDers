import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import '../models/student.dart';
import '../models/schedule_entry.dart';
import '../models/app_settings.dart';
import '../models/school_class.dart';

class StorageService extends ChangeNotifier {
  static const String _studentsBox = 'students';
  static const String _schedulesBox = 'schedules';
  static const String _settingsBox = 'settings';
  static const String _classesBox = 'classes';
  static const String _lessonTimesBox = 'lessonTimes';
  static const String _subjectsBox = 'subjects';

  late Box<Student> _students;
  late Box<ScheduleEntry> _schedules;
  late Box<AppSettings> _settings;
  late Box<SchoolClass> _classes;
  late Box _lessonTimes;
  late Box _subjects;

  late String dataPath;

  Future<void> init() async {
    // Create BotDers data folder in Documents
    final docsDir = await getApplicationDocumentsDirectory();
    final botDersDir = Directory('${docsDir.path}${Platform.pathSeparator}BotDers');
    if (!await botDersDir.exists()) {
      await botDersDir.create(recursive: true);
    }
    dataPath = botDersDir.path;

    await Hive.initFlutter(botDersDir.path);
    Hive.registerAdapter(StudentAdapter());
    Hive.registerAdapter(ScheduleEntryAdapter());
    Hive.registerAdapter(AppSettingsAdapter());
    Hive.registerAdapter(SchoolClassAdapter());

    _students = await _openBoxSafe<Student>(_studentsBox);
    _schedules = await _openBoxSafe<ScheduleEntry>(_schedulesBox);
    _settings = await _openBoxSafe<AppSettings>(_settingsBox);
    _classes = await _openBoxSafe<SchoolClass>(_classesBox);
    _lessonTimes = await _openBoxSafe(_lessonTimesBox);
    _subjects = await _openBoxSafe(_subjectsBox);

    if (_settings.isEmpty) {
      await _settings.put('main', AppSettings(adminPassword: '1234'));
    }

    // Initialize default lesson times if empty
    if (_lessonTimes.isEmpty) {
      await _initDefaultLessonTimes();
    }

    // Initialize default subjects if empty
    if (!_subjects.containsKey('categories')) {
      await _initDefaultSubjects();
    }
  }

  Future<Box<T>> _openBoxSafe<T>(String name) async {
    try {
      return await Hive.openBox<T>(name);
    } catch (e) {
      debugPrint('Error opening box $name: $e. Deleting and recreating...');
      await Hive.deleteBoxFromDisk(name);
      return await Hive.openBox<T>(name);
    }
  }

  // ========== Settings ==========
  AppSettings get settings => _settings.get('main') ?? AppSettings();

  Future<void> updatePassword(String newPassword) async {
    final s = settings;
    s.adminPassword = newPassword;
    await _settings.put('main', s);
  }

  bool checkPassword(String password) {
    return settings.adminPassword == password;
  }

  // ========== Classes ==========
  List<SchoolClass> get allClasses => _classes.values.toList();

  SchoolClass? getClassById(String id) {
    try {
      return _classes.values.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  String getClassName(String classId) {
    return getClassById(classId)?.name ?? 'Bilinmeyen Sınıf';
  }

  Future<void> addClass(SchoolClass schoolClass) async {
    await _classes.put(schoolClass.id, schoolClass);
  }

  Future<void> updateClass(SchoolClass schoolClass) async {
    await _classes.put(schoolClass.id, schoolClass);
  }

  Future<void> deleteClass(String id) async {
    await _classes.delete(id);
    // Delete all schedules for this class
    final entries = _schedules.values.where((e) => e.classId == id).toList();
    for (final entry in entries) {
      await _schedules.delete(entry.id);
    }
    // Remove classId from students in this class
    final students = _students.values.where((s) => s.classId == id).toList();
    for (final student in students) {
      student.classId = '';
      await _students.put(student.id, student);
    }
  }

  // ========== Students ==========
  List<Student> get allStudents => _students.values.toList();

  Future<void> addStudent(Student student) async {
    await _students.put(student.id, student);
  }

  Future<void> updateStudent(Student student) async {
    await _students.put(student.id, student);
  }

  Future<void> deleteStudent(String id) async {
    await _students.delete(id);
  }

  List<Student> getStudentsByClass(String classId) {
    return _students.values.where((s) => s.classId == classId).toList();
  }

  List<Student> findStudentsByFirstName(String firstName) {
    final normalized = _normalize(firstName);
    return _students.values.where((s) {
      return _normalize(s.firstName) == normalized;
    }).toList();
  }

  Student? findStudentByFullName(String firstName, String lastName) {
    final normFirst = _normalize(firstName);
    final normLast = _normalize(lastName);
    try {
      return _students.values.firstWhere((s) {
        return _normalize(s.firstName) == normFirst && _normalize(s.lastName) == normLast;
      });
    } catch (_) {
      return null;
    }
  }

  Student? findStudentByName(String input) {
    final normalized = _normalize(input);
    // Try exact full name match first
    for (final s in _students.values) {
      if (_normalize(s.fullName) == normalized) return s;
    }
    // Try first name only
    final byFirst = findStudentsByFirstName(input);
    if (byFirst.length == 1) return byFirst.first;
    return null;
  }

  // ========== Schedules ==========
  List<ScheduleEntry> get allSchedules => _schedules.values.toList();

  List<ScheduleEntry> getSchedulesForClass(String classId) {
    return _schedules.values
        .where((e) => e.classId == classId)
        .toList()
      ..sort((a, b) {
        final dayComp = a.dayOfWeek.compareTo(b.dayOfWeek);
        if (dayComp != 0) return dayComp;
        return a.startTime.compareTo(b.startTime);
      });
  }

  List<ScheduleEntry> getSchedulesForClassAndDay(String classId, int dayOfWeek) {
    return _schedules.values
        .where((e) => e.classId == classId && e.dayOfWeek == dayOfWeek)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  Future<void> addScheduleEntry(ScheduleEntry entry) async {
    await _schedules.put(entry.id, entry);
  }

  Future<void> updateScheduleEntry(ScheduleEntry entry) async {
    await _schedules.put(entry.id, entry);
  }

  Future<void> deleteScheduleEntry(String id) async {
    await _schedules.delete(id);
  }

  Future<void> deleteSchedulesForClass(String classId) async {
    final entries = _schedules.values.where((e) => e.classId == classId).toList();
    for (final entry in entries) {
      await _schedules.delete(entry.id);
    }
  }

  Future<void> deleteSchedulesForClassAndDay(String classId, int dayOfWeek) async {
    final entries = _schedules.values
        .where((e) => e.classId == classId && e.dayOfWeek == dayOfWeek)
        .toList();
    for (final entry in entries) {
      await _schedules.delete(entry.id);
    }
  }

  Future<void> bulkAddScheduleEntries(List<ScheduleEntry> entries) async {
    for (final entry in entries) {
      await _schedules.put(entry.id, entry);
    }
  }

  // ========== Lesson Time Configuration ==========
  // Default lesson times (list of "HH:mm-HH:mm" strings)
  // Stored as: 'default' -> List<String>, 'day_1' -> List<String> (override for Monday), etc.

  Future<void> _initDefaultLessonTimes() async {
    await _lessonTimes.put('default', <String>[
      '08:30-09:15',
      '09:25-10:10',
      '10:20-11:05',
      '11:15-12:00',
      '13:00-13:45',
      '13:55-14:40',
      '14:50-15:35',
      '15:45-16:30',
    ]);
    // Active days (1=Mon..7=Sun), default Mon-Fri
    await _lessonTimes.put('activeDays', <int>[1, 2, 3, 4, 5]);
  }

  List<String> get defaultLessonTimes {
    final val = _lessonTimes.get('default');
    if (val is List) return val.cast<String>();
    return ['08:30-09:15', '09:25-10:10', '10:20-11:05', '11:15-12:00',
            '13:00-13:45', '13:55-14:40', '14:50-15:35', '15:45-16:30'];
  }

  Future<void> setDefaultLessonTimes(List<String> times) async {
    await _lessonTimes.put('default', times);
  }

  List<String> getLessonTimesForDay(int dayOfWeek) {
    final override = _lessonTimes.get('day_$dayOfWeek');
    if (override is List && override.isNotEmpty) return override.cast<String>();
    return defaultLessonTimes;
  }

  Future<void> setLessonTimesForDay(int dayOfWeek, List<String> times) async {
    await _lessonTimes.put('day_$dayOfWeek', times);
  }

  Future<void> clearLessonTimesForDay(int dayOfWeek) async {
    await _lessonTimes.delete('day_$dayOfWeek');
  }

  bool hasDayOverride(int dayOfWeek) {
    final override = _lessonTimes.get('day_$dayOfWeek');
    return override is List && override.isNotEmpty;
  }

  List<int> get activeDays {
    final val = _lessonTimes.get('activeDays');
    if (val is List) return val.cast<int>();
    return [1, 2, 3, 4, 5];
  }

  Future<void> setActiveDays(List<int> days) async {
    await _lessonTimes.put('activeDays', days);
  }

  // ========== Duration Settings ==========
  int getLessonDuration() => _lessonTimes.get('lessonDuration', defaultValue: 40) as int;
  int getBreakDuration() => _lessonTimes.get('breakDuration', defaultValue: 10) as int;
  int getLunchBreakAfterLesson() => _lessonTimes.get('lunchAfterLesson', defaultValue: 4) as int;
  int getLunchBreakDuration() => _lessonTimes.get('lunchDuration', defaultValue: 60) as int;

  Future<void> setLessonDuration(int minutes) async { await _lessonTimes.put('lessonDuration', minutes); notifyListeners(); }
  Future<void> setBreakDuration(int minutes) async { await _lessonTimes.put('breakDuration', minutes); notifyListeners(); }
  Future<void> setLunchBreakAfterLesson(int lesson) async { await _lessonTimes.put('lunchAfterLesson', lesson); notifyListeners(); }
  Future<void> setLunchBreakDuration(int minutes) async { await _lessonTimes.put('lunchDuration', minutes); notifyListeners(); }

  // ========== App Preferences ==========
  String get selectedMascot => _lessonTimes.get('selectedMascot', defaultValue: 'robot') as String;
  Future<void> setSelectedMascot(String mascot) async { await _lessonTimes.put('selectedMascot', mascot); notifyListeners(); }

  String get selectedVoiceModel => _lessonTimes.get('selectedVoiceModel', defaultValue: 'tr_TR-dfki-medium') as String;
  Future<void> setSelectedVoiceModel(String model) async { await _lessonTimes.put('selectedVoiceModel', model); notifyListeners(); }

  // Mascot display preferences
  bool get mascotHeadOnly => _lessonTimes.get('mascotHeadOnly', defaultValue: false) as bool;
  Future<void> setMascotHeadOnly(bool value) async { await _lessonTimes.put('mascotHeadOnly', value); notifyListeners(); }

  String get mascotSize => _lessonTimes.get('mascotSize', defaultValue: 'medium') as String; // small, medium, large, fullscreen
  Future<void> setMascotSize(String size) async { await _lessonTimes.put('mascotSize', size); notifyListeners(); }

  // Chat display mode: visible, hidden, compact
  String get chatDisplayMode => _lessonTimes.get('chatDisplayMode', defaultValue: 'visible') as String;
  Future<void> setChatDisplayMode(String mode) async { await _lessonTimes.put('chatDisplayMode', mode); notifyListeners(); }

  // Chat position: center, top, bottom
  String get chatPosition => _lessonTimes.get('chatPosition', defaultValue: 'center') as String;
  Future<void> setChatPosition(String pos) async { await _lessonTimes.put('chatPosition', pos); notifyListeners(); }

  // Chat text font size (12-28, default 16)
  int get chatTextSize => _lessonTimes.get('chatTextSize', defaultValue: 16) as int;
  Future<void> setChatTextSize(int size) async { await _lessonTimes.put('chatTextSize', size); notifyListeners(); }

  // Status text visibility
  bool get showStatusText => _lessonTimes.get('showStatusText', defaultValue: true) as bool;
  Future<void> setShowStatusText(bool value) async { await _lessonTimes.put('showStatusText', value); notifyListeners(); }

  // Theme / background color
  String get themeMode => _lessonTimes.get('themeMode', defaultValue: 'default') as String;
  Future<void> setThemeMode(String mode) async { await _lessonTimes.put('themeMode', mode); notifyListeners(); }

  // Custom gradient colors
  int get customBgColor1 => _lessonTimes.get('customBgColor1', defaultValue: 0xFF1A237E) as int;
  int get customBgColor2 => _lessonTimes.get('customBgColor2', defaultValue: 0xFF283593) as int;
  int get customBgColor3 => _lessonTimes.get('customBgColor3', defaultValue: 0xFF3949AB) as int;
  Future<void> setCustomBgColors(int c1, int c2, int c3) async {
    await _lessonTimes.put('customBgColor1', c1);
    await _lessonTimes.put('customBgColor2', c2);
    await _lessonTimes.put('customBgColor3', c3);
    notifyListeners();
  }

  // Bot name customization
  String get botName => _lessonTimes.get('botName', defaultValue: 'BotDers') as String;
  Future<void> setBotName(String name) async { await _lessonTimes.put('botName', name); notifyListeners(); }

  // Fullscreen window mode
  bool get isFullscreen => _lessonTimes.get('isFullscreen', defaultValue: false) as bool;
  Future<void> setIsFullscreen(bool value) async { await _lessonTimes.put('isFullscreen', value); notifyListeners(); }

  // ========== Subject Categories ==========
  Future<void> _initDefaultSubjects() async {
    final defaultCategories = <String, List<String>>{
      'Temel Dersler': ['Matematik', 'Türkçe', 'Fen Bilimleri', 'Sosyal Bilgiler'],
      'Yabancı Dil': ['İngilizce'],
      'Sanat ve Spor': ['Müzik', 'Beden Eğitimi', 'Görsel Sanatlar'],
      'Diğer': ['Din Kültürü', 'Bilişim', 'Teknoloji Tasarım'],
    };
    await _subjects.put('categories', defaultCategories.keys.toList());
    for (final entry in defaultCategories.entries) {
      await _subjects.put('cat_${entry.key}', entry.value);
    }
  }

  List<String> get subjectCategories {
    final val = _subjects.get('categories');
    if (val is List) return val.cast<String>();
    return [];
  }

  List<String> getSubjectsForCategory(String category) {
    final val = _subjects.get('cat_$category');
    if (val is List) return val.cast<String>();
    return [];
  }

  List<String> get allSubjects {
    final result = <String>[];
    for (final cat in subjectCategories) {
      result.addAll(getSubjectsForCategory(cat));
    }
    return result;
  }

  Future<void> addSubjectCategory(String category) async {
    final cats = subjectCategories;
    if (!cats.contains(category)) {
      cats.add(category);
      await _subjects.put('categories', cats);
      await _subjects.put('cat_$category', <String>[]);
    }
  }

  Future<void> removeSubjectCategory(String category) async {
    final cats = subjectCategories;
    cats.remove(category);
    await _subjects.put('categories', cats);
    await _subjects.delete('cat_$category');
  }

  Future<void> addSubjectToCategory(String category, String subject) async {
    final subjects = getSubjectsForCategory(category);
    if (!subjects.contains(subject)) {
      subjects.add(subject);
      await _subjects.put('cat_$category', subjects);
    }
  }

  Future<void> removeSubjectFromCategory(String category, String subject) async {
    final subjects = getSubjectsForCategory(category);
    subjects.remove(subject);
    await _subjects.put('cat_$category', subjects);
  }

  Future<void> renameSubjectCategory(String oldName, String newName) async {
    final cats = subjectCategories;
    final idx = cats.indexOf(oldName);
    if (idx >= 0) {
      cats[idx] = newName;
      await _subjects.put('categories', cats);
      final subjects = getSubjectsForCategory(oldName);
      await _subjects.put('cat_$newName', subjects);
      await _subjects.delete('cat_$oldName');
    }
  }

  // ========== Helpers ==========
  String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll('İ', 'i')
        .replaceAll('I', 'ı')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
