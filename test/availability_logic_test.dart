import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/logic/availability.dart';
import 'package:ders_takip/models/availability_slot.dart';
import 'package:ders_takip/models/lesson_rule.dart';

LessonRule rule(int weekday, int start, int duration) => LessonRule(
  studentId: 's1',
  weekday: weekday,
  startMinutes: start,
  durationMinutes: duration,
);

AvailabilitySlot slot(int weekday, int start) =>
    AvailabilitySlot(weekday: weekday, startMinutes: start);

void main() {
  test('gridSlotStarts 08:00–22:30 arası 30 slot', () {
    expect(gridSlotStarts.first, 480);
    expect(gridSlotStarts.last, 1350);
    expect(gridSlotStarts, hasLength(30));
  });

  test('45 dk ders 18:00 ve 18:30 slotlarını doldurur, 19:00u doldurmaz', () {
    final r = [rule(2, 1080, 45)];
    expect(lessonAt(r, 2, 1080), isNotNull);
    expect(lessonAt(r, 2, 1110), isNotNull);
    expect(lessonAt(r, 2, 1140), isNull);
  });

  test('19:15 başlayan ders 19:00 ve 19:30 slotlarını doldurur', () {
    final r = [rule(4, 1155, 60)];
    expect(lessonAt(r, 4, 1140), isNotNull);
    expect(lessonAt(r, 4, 1170), isNotNull);
    expect(lessonAt(r, 4, 1200), isNotNull);
    expect(lessonAt(r, 4, 1230), isNull);
  });

  test('Uç uca değme dolu sayılmaz; başka gün etkilenmez', () {
    final r = [rule(2, 1080, 60)]; // 18:00–19:00
    expect(lessonAt(r, 2, 1050), isNull); // 17:30–18:00
    expect(lessonAt(r, 3, 1080), isNull);
  });

  test('Silinmiş ders slotu doldurmaz', () {
    final r = [rule(2, 1080, 60).copyWith(deletedAt: DateTime.now().toUtc())];
    expect(lessonAt(r, 2, 1080), isNull);
  });

  test('Birden çok ders kesişirse en erken başlayan döner', () {
    final r = [rule(2, 1110, 60), rule(2, 1090, 30)];
    expect(lessonAt(r, 2, 1080)!.startMinutes, 1090);
  });

  test('Ardışık açık slotlar birleşir, dolu slot aralığı böler', () {
    final slots = [
      for (final s in [960, 990, 1020, 1050, 1080, 1110, 1140]) slot(2, s),
    ];
    final ranges = freeRanges(slots, [rule(2, 1080, 60)]);
    expect(ranges, [
      (weekday: 2, startMinutes: 960, endMinutes: 1080),
      (weekday: 2, startMinutes: 1140, endMinutes: 1170),
    ]);
  });

  test('Silinmiş slotlar yok sayılır, günler sıralanır', () {
    final slots = [
      slot(4, 600),
      slot(2, 600).copyWith(deletedAt: DateTime.now().toUtc()),
      slot(2, 660),
    ];
    expect(freeRanges(slots, []), [
      (weekday: 2, startMinutes: 660, endMinutes: 690),
      (weekday: 4, startMinutes: 600, endMinutes: 630),
    ]);
  });

  test('Paylaşım metni günleri Pazartesiden sıralar, boş günleri yazmaz', () {
    final text = formatShareText([
      (weekday: 4, startMinutes: 1020, endMinutes: 1140),
      (weekday: 2, startMinutes: 960, endMinutes: 1080),
      (weekday: 2, startMinutes: 1140, endMinutes: 1230),
    ]);
    expect(
      text,
      'Müsait olduğum saatler:\n'
      'Salı: 16:00–18:00, 19:00–20:30\n'
      'Perşembe: 17:00–19:00',
    );
  });

  test('Boş aralık listesinde paylaşım metni null', () {
    expect(formatShareText([]), isNull);
  });
}
