import '../models/bot_profile.dart';
import '../models/schedule_entry.dart';

String _shift(String hhmm, int minutes) {
  final m = (Announcement(time: hhmm).minuteOfDay + minutes) % (24 * 60);
  final v = m < 0 ? m + 24 * 60 : m;
  return '${(v ~/ 60).toString().padLeft(2, '0')}:${(v % 60).toString().padLeft(2, '0')}';
}

/// Ders programındaki ders saatlerinden otomatik duyurular üretir.
/// Aynı gün aynı saatte başlayan dersler (farklı sınıflar) tek duyuru olur.
List<Announcement> buildScheduleAnnouncements(BotProfile p, Iterable<ScheduleEntry> all) {
  final cfg = p.scheduleLink;
  final entries = all.where((e) => cfg.classIds.isEmpty || cfg.classIds.contains(e.classId)).toList();
  final out = <Announcement>[];
  final byDay = <int, List<ScheduleEntry>>{};
  for (final e in entries) {
    byDay.putIfAbsent(e.dayOfWeek, () => []).add(e);
  }
  final hasSong = cfg.songId.isNotEmpty && p.songById(cfg.songId) != null;
  byDay.forEach((day, list) {
    final starts = <String, Set<String>>{}; // başlangıç saati -> dersler
    final ends = <String>{};
    for (final e in list) {
      final st = normalizeTime(e.startTime);
      starts.putIfAbsent(st, () => {}).add(e.subject.trim());
      ends.add(normalizeTime(e.endTime));
    }
    final startTimes = starts.keys.toList()..sort();
    for (final st in startTimes) {
      final subjects = starts[st]!.where((s) => s.isNotEmpty).toList();
      final ders = subjects.length == 1 ? subjects.first : 'ders';
      out.add(Announcement(
        id: 'auto_l_${day}_$st',
        label: 'Ders: $st',
        time: _shift(st, -cfg.minutesBefore),
        days: [day],
        type: hasSong ? 'both' : 'speak',
        songId: hasSong ? cfg.songId : '',
        text: cfg.lessonText.replaceAll('{ders}', ders).replaceAll('{baslangic}', st),
        repeat: cfg.repeat,
      ));
    }
    if (cfg.announceBreak && cfg.breakText.trim().isNotEmpty && startTimes.isNotEmpty) {
      final lastStart = startTimes.last;
      for (final en in ends) {
        // Günün son dersinin bitişi teneffüs değil; sonra başlayan bir ders varsa teneffüstür.
        if (en.compareTo(lastStart) >= 0) continue;
        out.add(Announcement(
          id: 'auto_b_${day}_$en',
          label: 'Teneffüs: $en',
          time: en,
          days: [day],
          type: 'speak',
          text: cfg.breakText,
          repeat: 1,
        ));
      }
    }
  });
  out.sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay));
  return out;
}
