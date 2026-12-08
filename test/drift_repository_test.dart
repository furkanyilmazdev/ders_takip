import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/data/database/app_database.dart';
import 'package:ders_takip/data/drift_lesson_rule_repository.dart';
import 'package:ders_takip/data/drift_student_repository.dart';
import 'package:ders_takip/models/lesson_rule.dart';
import 'package:ders_takip/models/student.dart';

void main() {
  late AppDatabase db;
  late DriftStudentRepository students;
  late DriftLessonRuleRepository rules;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    students = DriftStudentRepository(db);
    rules = DriftLessonRuleRepository(db);
  });

  tearDown(() => db.close());

  test('Öğrenci tüm alanlarıyla kaydedilip geri okunur', () async {
    final ayse = Student(name: 'Ayşe', meetLink: 'https://meet.google.com/x');
    await students.add(ayse);

    final saved = (await students.getAll()).single;
    expect(saved.id, ayse.id);
    expect(saved.name, 'Ayşe');
    expect(saved.meetLink, 'https://meet.google.com/x');
    expect(saved.updatedAt, ayse.updatedAt);
    expect(saved.updatedAt.isUtc, isTrue, reason: 'UTC bilgisi korunmalı');
  });

  test('Öğrenciler eklenme sırasıyla gelir', () async {
    await students.add(Student(name: 'Zeynep'));
    await students.add(Student(name: 'Ali'));
    expect((await students.getAll()).map((s) => s.name), ['Zeynep', 'Ali']);
  });

  test('Yumuşak silme ve geri alma', () async {
    final ayse = Student(name: 'Ayşe');
    await students.add(ayse);
    await students.add(Student(name: 'Mert'));

    await students.update(ayse.copyWith(deletedAt: DateTime.now().toUtc()));
    expect((await students.getAll()).map((s) => s.name), ['Mert']);

    await students.update(ayse.copyWith(clearDeletedAt: true));
    expect((await students.getAll()).map((s) => s.name), ['Ayşe', 'Mert']);
  });

  test('Ders kuralı kaydedilir, silinince listeden çıkar', () async {
    final ayse = Student(name: 'Ayşe');
    await students.add(ayse);
    final rule = LessonRule(
      studentId: ayse.id,
      weekday: DateTime.tuesday,
      startMinutes: 19 * 60,
      durationMinutes: 90,
    );
    await rules.add(rule);

    final saved = (await rules.getAll()).single;
    expect(saved.studentId, ayse.id);
    expect(saved.weekday, DateTime.tuesday);
    expect(saved.startMinutes, 19 * 60);
    expect(saved.durationMinutes, 90);

    await rules.update(rule.copyWith(deletedAt: DateTime.now().toUtc()));
    expect(await rules.getAll(), isEmpty);
  });

  test('Olmayan öğrenciye ders kuralı eklenemez (yabancı anahtar)', () async {
    final orphan = LessonRule(studentId: 'yok', weekday: 1, startMinutes: 600);
    expect(() => rules.add(orphan), throwsA(isA<SqliteException>()));
  });
}
