import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/data/availability_repository.dart';
import 'package:ders_takip/data/database/app_database.dart';
import 'package:ders_takip/data/drift_availability_repository.dart';
import 'package:ders_takip/data/drift_lesson_rule_repository.dart';
import 'package:ders_takip/data/drift_student_repository.dart';
import 'package:ders_takip/data/in_memory_availability_repository.dart';

void sharedTests(
  AvailabilityRepository Function() repo,
  Future<void> Function() extraRowCheck,
) {
  test('Açılan slotlar geri okunur', () async {
    await repo().setOpen([
      (weekday: 2, startMinutes: 960),
      (weekday: 2, startMinutes: 990),
    ], true);
    final all = await repo().getAll();
    expect(all.map((s) => s.key).toSet(), {
      (weekday: 2, startMinutes: 960),
      (weekday: 2, startMinutes: 990),
    });
    expect(all.every((s) => s.updatedAt.isUtc), isTrue);
  });

  test('Kapatılan slot listeden çıkar', () async {
    await repo().setOpen([(weekday: 2, startMinutes: 960)], true);
    await repo().setOpen([(weekday: 2, startMinutes: 960)], false);
    expect(await repo().getAll(), isEmpty);
  });

  test('Kapat sonra yeniden aç aynı satırı (aynı id) geri getirir', () async {
    await repo().setOpen([(weekday: 3, startMinutes: 1020)], true);
    final firstId = (await repo().getAll()).single.id;
    await repo().setOpen([(weekday: 3, startMinutes: 1020)], false);
    await repo().setOpen([(weekday: 3, startMinutes: 1020)], true);
    expect((await repo().getAll()).single.id, firstId);
    await extraRowCheck();
  });

  test('Zaten açık slotu yeniden açmak hata atmaz, kopya oluşturmaz', () async {
    await repo().setOpen([(weekday: 1, startMinutes: 480)], true);
    await repo().setOpen([(weekday: 1, startMinutes: 480)], true);
    expect(await repo().getAll(), hasLength(1));
  });
}

void main() {
  group('Drift', () {
    late AppDatabase db;
    late DriftAvailabilityRepository repo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = DriftAvailabilityRepository(db);
    });
    tearDown(() => db.close());

    sharedTests(() => repo, () async {
      expect(await db.select(db.availabilitySlots).get(), hasLength(1));
    });
  });

  test('Şema 1 veritabanı 2ye yükseltilince eski veriler korunur', () async {
    final oldDb = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
CREATE TABLE students (
id TEXT NOT NULL,
name TEXT NOT NULL,
meet_link TEXT NULL,
updated_at TEXT NOT NULL,
deleted_at TEXT NULL,
PRIMARY KEY (id)
)''');
          raw.execute('''
CREATE TABLE lesson_rules (
id TEXT NOT NULL,
student_id TEXT NOT NULL REFERENCES students (id),
weekday INTEGER NOT NULL,
start_minutes INTEGER NOT NULL,
duration_minutes INTEGER NOT NULL,
updated_at TEXT NOT NULL,
deleted_at TEXT NULL,
PRIMARY KEY (id)
)''');
          raw.execute(
            "INSERT INTO students (id, name, updated_at) VALUES ('s1', 'Ayşe', '2023-11-14T22:13:20.000Z')",
          );
          raw.execute(
            "INSERT INTO lesson_rules (id, student_id, weekday, start_minutes, duration_minutes, updated_at) VALUES ('r1', 's1', 2, 1140, 60, '2023-11-14T22:13:20.000Z')",
          );
          raw.execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(oldDb.close);

    expect((await DriftStudentRepository(oldDb).getAll()).single.name, 'Ayşe');
    expect(await DriftLessonRuleRepository(oldDb).getAll(), hasLength(1));
    expect(await DriftAvailabilityRepository(oldDb).getAll(), isEmpty);
  });

  group('InMemory', () {
    late InMemoryAvailabilityRepository repo;
    setUp(() => repo = InMemoryAvailabilityRepository());
    sharedTests(() => repo, () async {});
  });
}
