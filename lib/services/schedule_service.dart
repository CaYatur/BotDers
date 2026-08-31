import '../models/schedule_entry.dart';
import '../models/student.dart';
import 'storage_service.dart';

class ScheduleResult {
  final String message;
  final ScheduleEntry? currentEntry;
  final ScheduleEntry? nextEntry;
  final Duration? timeUntilNext;
  final bool isInClass;

  ScheduleResult({
    required this.message,
    this.currentEntry,
    this.nextEntry,
    this.timeUntilNext,
    this.isInClass = false,
  });
}

class ScheduleService {
  final StorageService _storage;

  ScheduleService(this._storage);

  ScheduleResult getScheduleInfoForStudent(Student student) {
    final classId = student.classId;
    if (classId.isEmpty) {
      return ScheduleResult(message: 'Henüz bir sınıfa atanmamışsın.');
    }
    return getScheduleInfo(classId);
  }

  ScheduleResult getScheduleInfo(String classId) {
    final now = DateTime.now();
    final dayOfWeek = now.weekday;
    final entries = _storage.getSchedulesForClassAndDay(classId, dayOfWeek);

    if (entries.isEmpty) {
      return ScheduleResult(
        message: 'Bugün ${ScheduleEntry.dayName(dayOfWeek)} günü ve ders programında bugün için ders bulunmuyor.',
      );
    }

    // Check if currently in a class
    for (final entry in entries) {
      final start = entry.startDateTime;
      final end = entry.endDateTime;
      if (now.isAfter(start) && now.isBefore(end)) {
        return ScheduleResult(
          message: 'Şu anda ${entry.subject} dersin var. Ders ${entry.endTime}\'de bitiyor.',
          currentEntry: entry,
          isInClass: true,
        );
      }
    }

    // Check if there's a next class today
    for (final entry in entries) {
      final start = entry.startDateTime;
      if (now.isBefore(start)) {
        final diff = start.difference(now);
        final minutes = diff.inMinutes;
        final hours = diff.inHours;

        String timeMsg;
        if (hours > 0) {
          final remainingMinutes = minutes % 60;
          timeMsg = '$hours saat ${remainingMinutes > 0 ? '$remainingMinutes dakika' : ''}';
        } else {
          timeMsg = '$minutes dakika';
        }

        return ScheduleResult(
          message: 'Sıradaki dersin ${entry.subject}. ${entry.startTime}\'de başlıyor, $timeMsg kaldı.',
          nextEntry: entry,
          timeUntilNext: diff,
        );
      }
    }

    // All classes for today are over - check tomorrow
    final tomorrowDay = (dayOfWeek % 7) + 1;
    final tomorrowEntries = _storage.getSchedulesForClassAndDay(classId, tomorrowDay);
    if (tomorrowEntries.isNotEmpty) {
      return ScheduleResult(
        message: 'Bugünkü dersler bitti. Yarın ${ScheduleEntry.dayName(tomorrowDay)} günü ilk dersin ${tomorrowEntries.first.subject}, ${tomorrowEntries.first.startTime}\'de.',
      );
    }

    return ScheduleResult(
      message: 'Bugünkü dersler bitti. Yarın ders yok.',
    );
  }

  String getFullDaySchedule(String classId, int dayOfWeek) {
    final entries = _storage.getSchedulesForClassAndDay(classId, dayOfWeek);
    if (entries.isEmpty) {
      return '${ScheduleEntry.dayName(dayOfWeek)} günü ders yok.';
    }

    final buffer = StringBuffer('${ScheduleEntry.dayName(dayOfWeek)} günü derslerin:\n');
    for (int i = 0; i < entries.length; i++) {
      buffer.writeln('${i + 1}. ${entries[i].subject} (${entries[i].startTime} - ${entries[i].endTime})');
    }
    return buffer.toString();
  }

  /// Returns which days have lessons for this class
  String getWeeklyOverview(String classId) {
    final dayNames = {1: 'Pazartesi', 2: 'Salı', 3: 'Çarşamba', 4: 'Perşembe', 5: 'Cuma', 6: 'Cumartesi', 7: 'Pazar'};
    final buffer = StringBuffer();
    bool hasAny = false;
    for (int day = 1; day <= 7; day++) {
      final entries = _storage.getSchedulesForClassAndDay(classId, day);
      if (entries.isNotEmpty) {
        hasAny = true;
        final subjects = entries.map((e) => e.subject).join(', ');
        buffer.writeln('${dayNames[day]}: $subjects');
      }
    }
    if (!hasAny) return 'Hiç ders programı bulunamadı.';
    return buffer.toString().trim();
  }

  /// When does the last lesson end today
  String getLastLessonEndTime(String classId) {
    final now = DateTime.now();
    final entries = _storage.getSchedulesForClassAndDay(classId, now.weekday);
    if (entries.isEmpty) return 'Bugün ders yok.';
    final lastEntry = entries.last;
    return 'Bugün dersler ${lastEntry.endTime}\'de bitiyor. Son ders: ${lastEntry.subject}.';
  }

  /// Schedule for a specific day
  String getScheduleForDay(String classId, int dayOfWeek) {
    final entries = _storage.getSchedulesForClassAndDay(classId, dayOfWeek);
    if (entries.isEmpty) {
      return '${ScheduleEntry.dayName(dayOfWeek)} günü ders yok.';
    }
    final parts = entries.map((e) => '${e.subject} (${e.startTime}-${e.endTime})').join(', ');
    return '${ScheduleEntry.dayName(dayOfWeek)}: $parts';
  }
}
