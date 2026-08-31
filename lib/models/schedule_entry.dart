import 'package:hive/hive.dart';

part 'schedule_entry.g.dart';

@HiveType(typeId: 1)
class ScheduleEntry extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String classId; // References SchoolClass.id

  @HiveField(2)
  int dayOfWeek; // 1=Monday ... 7=Sunday

  @HiveField(3)
  String startTime; // "08:30"

  @HiveField(4)
  String endTime; // "09:15"

  @HiveField(5)
  String subject; // "Matematik"

  @HiveField(6)
  int orderIndex; // ders sırası (1. ders, 2. ders...)

  ScheduleEntry({
    required this.id,
    required this.classId,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    required this.subject,
    this.orderIndex = 0,
  });

  DateTime get startDateTime {
    final parts = startTime.split(':');
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, int.parse(parts[0]), int.parse(parts[1]));
  }

  DateTime get endDateTime {
    final parts = endTime.split(':');
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, int.parse(parts[0]), int.parse(parts[1]));
  }

  static String dayName(int day) {
    switch (day) {
      case 1: return 'Pazartesi';
      case 2: return 'Salı';
      case 3: return 'Çarşamba';
      case 4: return 'Perşembe';
      case 5: return 'Cuma';
      case 6: return 'Cumartesi';
      case 7: return 'Pazar';
      default: return '';
    }
  }
}
