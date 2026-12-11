import 'dart:convert';

import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/models/default_profile.dart';
import 'package:bot_ders/models/face_config.dart';
import 'package:bot_ders/models/schedule_entry.dart';
import 'package:bot_ders/services/schedule_link.dart';
import 'package:bot_ders/services/text_matcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BotProfile roundTrip(BotProfile p) => BotProfile.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);

void main() {
  test('sayılar yazıyla ve rakamla okunuyor', () {
    expect(TextMatcher.parseNumber('7'), 7);
    expect(TextMatcher.parseNumber('sanırım on iki'), 12);
    expect(TextMatcher.parseNumber('yirmi beş dakika'), 25);
    expect(TextMatcher.parseNumber('Üç'), 3);
    expect(TextMatcher.parseNumber('bilmiyorum'), isNull);
  });

  test('özel günler ve tatiller', () {
    final p = buildDefaultProfile();
    expect(p.specialDaysOn(DateTime(2027, 4, 23)), isNotEmpty);
    expect(p.specialDaysOn(DateTime(2027, 4, 24)), isEmpty);
    expect(SpecialDay(date: '2027-05-01').matches(DateTime(2027, 5, 1)), isTrue);
    expect(SpecialDay(date: '2027-05-01').matches(DateTime(2028, 5, 1)), isFalse);
    p.holidays = ['2027-01-18..2027-01-29', '2027-04-23'];
    expect(p.isHoliday(DateTime(2027, 1, 20, 10)), isTrue);
    expect(p.isHoliday(DateTime(2027, 1, 29)), isTrue);
    expect(p.isHoliday(DateTime(2027, 1, 30)), isFalse);
    expect(p.isHoliday(DateTime(2027, 4, 23)), isTrue);
  });

  test('doğum günleri', () {
    final p = buildDefaultProfile();
    p.birthdays = [
      Birthday(name: 'Ayşe', date: '03-07'),
      Birthday(name: 'Can', date: '03-07'),
      Birthday(name: 'Ece', date: '03-07', enabled: false),
    ];
    final day = DateTime(2027, 3, 7);
    expect(p.birthdaysOn(day).map((b) => b.name), ['Ayşe', 'Can']);
    final msg = p.birthdayMessage(day);
    expect(msg, contains('Ayşe ve Can'));
    expect(msg, isNot(contains('Ece')));
    expect(p.birthdayMessage(DateTime(2027, 3, 8)), isEmpty);
    expect(p.partyDay(day), isTrue);
    p.features['birthdays'] = false;
    expect(p.birthdayMessage(day), isEmpty);
  });

  test('ders saatlerinden duyuru üretiliyor', () {
    final p = buildDefaultProfile();
    p.scheduleLink.minutesBefore = 5;
    p.scheduleLink.lessonText = '{ders} {baslangic} başlıyor';
    p.scheduleLink.announceBreak = true;
    p.scheduleLink.breakText = 'Teneffüs';
    final entries = [
      ScheduleEntry(id: '1', classId: 'a', dayOfWeek: 1, startTime: '09:00', endTime: '09:40', subject: 'Matematik'),
      ScheduleEntry(id: '2', classId: 'b', dayOfWeek: 1, startTime: '09:00', endTime: '09:40', subject: 'Türkçe'),
      ScheduleEntry(id: '3', classId: 'a', dayOfWeek: 1, startTime: '9.50', endTime: '10:30', subject: 'Fen'),
    ];
    final out = buildScheduleAnnouncements(p, entries);
    final lessons = out.where((a) => a.id.startsWith('auto_l_')).toList();
    expect(lessons.map((a) => a.time), ['08:55', '09:45']);
    expect(lessons.first.text, 'ders 09:00 başlıyor');
    expect(lessons.last.text, 'Fen 09:50 başlıyor');
    final breaks = out.where((a) => a.id.startsWith('auto_b_')).toList();
    expect(breaks.map((a) => a.time), ['09:40']);
    p.scheduleLink.classIds = ['b'];
    expect(buildScheduleAnnouncements(p, entries).where((a) => a.id.startsWith('auto_l_')).length, 1);
  });

  test('gelen-giden saat aralıkları', () {
    final s = PresenceSettings();
    expect(s.modeAt(DateTime(2027, 1, 4, 8, 15)), 'arrive');
    expect(s.modeAt(DateTime(2027, 1, 4, 16)), 'depart');
    expect(s.modeAt(DateTime(2027, 1, 4, 13)), 'generic');
  });

  test('gece görünümü', () {
    final f = FaceConfig()
      ..autoNight = true
      ..nightStart = '19:00'
      ..nightEnd = '07:00'
      ..nightEyeColor = const Color(0xFF112233);
    expect(f.isNight(DateTime(2027, 1, 1, 22)), isTrue);
    expect(f.isNight(DateTime(2027, 1, 1, 6, 59)), isTrue);
    expect(f.isNight(DateTime(2027, 1, 1, 7)), isFalse);
    expect(f.isNight(DateTime(2027, 1, 1, 12)), isFalse);
    expect(f.forTime(DateTime(2027, 1, 1, 12)), same(f));
    expect(f.forTime(DateTime(2027, 1, 1, 23)).eyeColor, const Color(0xFF112233));
    f.autoNight = false;
    expect(f.isNight(DateTime(2027, 1, 1, 22)), isFalse);
  });

  test('yeni ayarlar dışa aktarılıp geri alınınca aynı kalıyor', () {
    final p = buildDefaultProfile();
    p.face
      ..bgStyle = 'radial'
      ..particles = 'snow'
      ..particleAmount = 0.7
      ..frame = true
      ..accessory = 'crown'
      ..autoNight = true
      ..nightStart = '20:30'
      ..faceScale = 0.8
      ..faceOffsetY = 0.1
      ..flip = true
      ..emotionColors = true
      ..emotionEyeColors['sad'] = const Color(0xFF3355FF);
    p.interaction
      ..tapAction = 'joke'
      ..doubleTapAction = 'quiz'
      ..mirrorFaceGaze = true
      ..idleExpressionSeconds = 40;
    p.screen
      ..clockPosition = 'bottomLeft'
      ..notices = ['Veli toplantısı Cuma']
      ..readNoticesAloud = true;
    p.noise
      ..thresholdDb = -20
      ..showMeter = true;
    p.birthdays = [Birthday(name: 'Ayşe', date: '03-07')];
    p.birthdayTime = '09:10';
    p.games.guessMax = 50;
    final q = roundTrip(p);
    expect(jsonEncode(q.toJson()), jsonEncode(p.toJson()));
    expect(q.face.accessory, 'crown');
    expect(q.face.emotionEyeColors['sad'], const Color(0xFF3355FF));
    expect(q.interaction.doubleTapAction, 'quiz');
    expect(q.screen.notices, ['Veli toplantısı Cuma']);
    expect(q.birthdays.single.name, 'Ayşe');
    expect(q.games.guessMax, 50);
  });

  test('bozuk değerler güvenli değerlere dönüyor', () {
    final j = buildDefaultProfile().toJson();
    (j['face'] as Map)['particles'] = 'roket';
    (j['face'] as Map)['faceScale'] = 99;
    (j['interaction'] as Map)['tapAction'] = 'uç';
    (j['screen'] as Map)['clockPosition'] = 'ortada';
    final p = BotProfile.fromJson(jsonDecode(jsonEncode(j)) as Map<String, dynamic>);
    expect(p.face.particles, 'none');
    expect(p.face.faceScale, lessThanOrEqualTo(2));
    expect(InteractionSettings.actionLabels.containsKey(p.interaction.tapAction), isTrue);
    expect(ScreenSettings.clockPositions.containsKey(p.screen.clockPosition), isTrue);
  });

  test('varsayılan profilde hazır içerik var', () {
    final p = buildDefaultProfile();
    expect(p.quiz.length, greaterThanOrEqualTo(15));
    expect(p.conversation.facts, isNotEmpty);
    expect(p.quickPhrases, isNotEmpty);
    expect(p.qa.any((q) => q.action == 'guess'), isTrue);
    expect(p.qa.any((q) => q.action == 'notice'), isTrue);
  });
}
