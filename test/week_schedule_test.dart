import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/logic/week_schedule.dart';
import 'package:ders_takip/models/lesson_rule.dart';

void main() {
  test('Pazartesi bulunur (4 Aralık 2026 Cuma -> 30 Kasım)', () {
    expect(startOfWeek(DateTime(2026, 12, 4, 15, 30)), DateTime(2026, 11, 30));
  });

  test('Salı 19:00 kuralı o haftanın salısına düşer', () {
    final rule = LessonRule(
      studentId: 's1',
      weekday: DateTime.tuesday,
      startMinutes: 19 * 60,
    );
    final week = buildWeek(DateTime(2026, 12, 4), [rule]);

    expect(week, hasLength(1));
    expect(week.first.start, DateTime(2026, 12, 1, 19, 0));
    expect(week.first.end, DateTime(2026, 12, 1, 20, 0));
  });

  test('Yılı aşan hafta: pazar dersi 3 Ocak 2027 olur', () {
    final rule = LessonRule(
      studentId: 's1',
      weekday: DateTime.sunday,
      startMinutes: 10 * 60,
    );
    final week = buildWeek(DateTime(2026, 12, 31), [rule]);
    expect(week.first.start, DateTime(2027, 1, 3, 10, 0));
  });

  test('Silinmiş kural programda yer almaz', () {
    final rule = LessonRule(
      studentId: 's1',
      weekday: DateTime.monday,
      startMinutes: 600,
      deletedAt: DateTime.now().toUtc(),
    );
    expect(buildWeek(DateTime(2026, 12, 4), [rule]), isEmpty);
  });

  test('Dersler saat sırasına dizilir', () {
    final lateRule = LessonRule(studentId: 'a', weekday: 5, startMinutes: 1200);
    final earlyRule = LessonRule(studentId: 'b', weekday: 1, startMinutes: 600);
    final week = buildWeek(DateTime(2026, 12, 4), [lateRule, earlyRule]);
    expect(week.map((o) => o.rule.studentId), ['b', 'a']);
  });

  test('Sıradaki ders: bitmiş dersi atlar, devam edeni döndürür', () {
    final rule = LessonRule(studentId: 's1', weekday: 5, startMinutes: 19 * 60);
    // Cuma 19:30: ders devam ediyor.
    final live = findNextLesson(DateTime(2026, 12, 4, 19, 30), [rule]);
    expect(live!.start, DateTime(2026, 12, 4, 19, 0));
    // Cuma 21:00: bu haftaki bitti, gelecek cuma döner.
    final next = findNextLesson(DateTime(2026, 12, 4, 21, 0), [rule]);
    expect(next!.start, DateTime(2026, 12, 11, 19, 0));
  });

  group('findConflicts', () {
    final existing = LessonRule(
      studentId: 's1',
      weekday: DateTime.tuesday,
      startMinutes: 19 * 60,
      durationMinutes: 60,
    );

    test('Üst üste binen ders çakışma sayılır', () {
      final c = findConflicts(
        [existing],
        weekday: DateTime.tuesday,
        startMinutes: 19 * 60 + 30,
        durationMinutes: 60,
      );
      expect(c, [existing]);
    });

    test('Biri bitince başlayan ders çakışma değildir', () {
      final c = findConflicts(
        [existing],
        weekday: DateTime.tuesday,
        startMinutes: 20 * 60,
        durationMinutes: 60,
      );
      expect(c, isEmpty);
    });

    test('Başka gündeki ve silinmiş dersler dikkate alınmaz', () {
      final deleted = existing.copyWith(deletedAt: DateTime.now());
      final c = findConflicts(
        [deleted],
        weekday: DateTime.tuesday,
        startMinutes: 19 * 60,
        durationMinutes: 60,
      );
      expect(c, isEmpty);
      expect(
        findConflicts(
          [existing],
          weekday: DateTime.wednesday,
          startMinutes: 19 * 60,
          durationMinutes: 60,
        ),
        isEmpty,
      );
    });
  });
}
