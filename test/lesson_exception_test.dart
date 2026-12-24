import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/data/database/app_database.dart';
import 'package:ders_takip/data/drift_availability_repository.dart';
import 'package:ders_takip/data/drift_lesson_exception_repository.dart';
import 'package:ders_takip/data/drift_lesson_rule_repository.dart';
import 'package:ders_takip/data/drift_student_repository.dart';
import 'package:ders_takip/data/in_memory_lesson_exception_repository.dart';
import 'package:ders_takip/data/lesson_exception_repository.dart';
import 'package:ders_takip/data/providers.dart';
import 'package:ders_takip/logic/availability.dart';
import 'package:ders_takip/logic/week_schedule.dart';
import 'package:ders_takip/main.dart';
import 'package:ders_takip/models/availability_slot.dart';
import 'package:ders_takip/models/lesson_exception.dart';
import 'package:ders_takip/models/lesson_rule.dart';
import 'package:ders_takip/models/student.dart';
import 'package:ders_takip/screens/add_lesson_sheet.dart';

void main() {
  // Her Salı 19:00; 22 Aralık 2026 Salı.
  final rule = LessonRule(
    id: 'r1',
    studentId: 's1',
    weekday: DateTime.tuesday,
    startMinutes: 19 * 60,
  );
  final tuesday = DateTime(2026, 12, 22);
  final cancelled = LessonException.cancelled(
    ruleId: 'r1',
    originalDate: tuesday,
  );
  LessonException movedTo(DateTime date, int minutes) => LessonException.moved(
    ruleId: 'r1',
    originalDate: tuesday,
    newDate: date,
    newStartMinutes: minutes,
  );

  group('Haftalık program', () {
    test('İptal yalnızca o haftayı etkiler, ders işaretli kalır', () {
      expect(buildWeek(tuesday, [rule], [cancelled]).single.isCancelled, true);
      final nextWeek = buildWeek(DateTime(2026, 12, 29), [rule], [cancelled]);
      expect(nextWeek.single.isCancelled, false);
    });

    test('Aynı haftada taşınan ders yeni gün ve saatinde görünür', () {
      final o = buildWeek(
        tuesday,
        [rule],
        [movedTo(DateTime(2026, 12, 24), 17 * 60)],
      ).single;
      expect(o.start, DateTime(2026, 12, 24, 17));
      expect(o.end, DateTime(2026, 12, 24, 18));
      expect(o.originalStart, DateTime(2026, 12, 22, 19));
      expect(o.isMoved, true);
    });

    test('Başka haftaya taşınan ders eskisinden çıkar, yenisine eklenir', () {
      final e = [movedTo(DateTime(2027, 1, 2), 11 * 60)];
      expect(buildWeek(tuesday, [rule], e), isEmpty);
      expect(buildWeek(DateTime(2026, 12, 29), [rule], e).map((o) => o.start), [
        DateTime(2026, 12, 29, 19),
        DateTime(2027, 1, 2, 11),
      ]);
    });

    test('Silinmiş kuralın ve geri alınmış istisnanın etkisi yoktur', () {
      final e = movedTo(DateTime(2026, 12, 24), 17 * 60);
      final deletedRule = rule.copyWith(deletedAt: DateTime.now().toUtc());
      expect(buildWeek(tuesday, [deletedRule], [e]), isEmpty);
      final undone = buildWeek(tuesday, [rule], [e.restamped(deleted: true)]);
      expect(undone.single.start, DateTime(2026, 12, 22, 19));
    });

    test('Sıradaki ders iptali atlar, taşınanı bulur', () {
      final now = DateTime(2026, 12, 21, 12);
      expect(
        findNextLesson(now, [rule], [cancelled])!.start,
        DateTime(2026, 12, 29, 19),
      );
      expect(
        findNextLesson(
          now,
          [rule],
          [movedTo(DateTime(2026, 12, 23), 600)],
        )!.start,
        DateTime(2026, 12, 23, 10),
      );
    });
  });

  test('Erteleme çakışması: kendisi ve iptaller sayılmaz', () {
    final other = LessonRule(
      id: 'r2',
      studentId: 's2',
      weekday: DateTime.thursday,
      startMinutes: 17 * 60,
    );
    final lesson = buildWeek(tuesday, [rule]).single;
    List<String> conflicts(
      DateTime day,
      int minutes, [
      List<LessonException> e = const [],
    ]) => findMoveConflicts(
      lesson,
      [rule, other],
      e,
      newDate: day,
      newStartMinutes: minutes,
    ).map((o) => o.rule.id).toList();

    final thursday = DateTime(2026, 12, 24);
    expect(conflicts(thursday, 17 * 60 + 30), ['r2']);
    expect(conflicts(thursday, 18 * 60), isEmpty);
    expect(conflicts(tuesday, 19 * 60 + 30), isEmpty);
    expect(
      conflicts(thursday, 17 * 60, [
        LessonException.cancelled(ruleId: 'r2', originalDate: thursday),
      ]),
      isEmpty,
    );
  });

  test('Paylaşım: taşınmış dersin saati, ders bitene kadar dolu sayılır', () {
    final e = [movedTo(DateTime(2026, 12, 24), 17 * 60)];
    final slots = [AvailabilitySlot(weekday: 4, startMinutes: 17 * 60)];
    List<FreeRange> freeAt(DateTime now) => freeRanges(slots, [
      rule,
      ...upcomingMovedLessons([rule], e, now),
    ]);
    expect(freeAt(DateTime(2026, 12, 24, 17, 30)), isEmpty);
    expect(freeAt(DateTime(2026, 12, 24, 18)), hasLength(1));
  });

  void repositoryTests(Future<LessonExceptionRepository> Function() create) {
    test('Kaydedilir, üzerine yazılır, geri alınır', () async {
      final repo = await create();
      await repo.save(movedTo(DateTime(2026, 12, 24), 1020));
      final saved = (await repo.getAll()).single;
      expect(saved.originalDate, tuesday);
      expect(saved.newDate, DateTime(2026, 12, 24));
      expect(saved.newStartMinutes, 1020);
      expect(saved.updatedAt.isUtc, true);

      await repo.save(cancelled);
      expect((await repo.getAll()).single.isCancelled, true);

      await repo.save(cancelled.restamped(deleted: true));
      expect(await repo.getAll(), isEmpty);
    });
  }

  group('Bellek içi depo', () {
    repositoryTests(() async => InMemoryLessonExceptionRepository());
  });
  group('Drift deposu', () {
    repositoryTests(() async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      await DriftStudentRepository(db).add(Student(id: 's1', name: 'Elif'));
      await DriftLessonRuleRepository(db).add(rule);
      return DriftLessonExceptionRepository(db);
    });
  });

  test('Şema 2 veritabanı 3e yükseltilince eski veriler korunur', () async {
    const time = '2026-12-21T10:00:00.000Z';
    final db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE students (id TEXT NOT NULL PRIMARY KEY, '
            'name TEXT NOT NULL, meet_link TEXT NULL, '
            'updated_at TEXT NOT NULL, deleted_at TEXT NULL)',
          );
          raw.execute(
            'CREATE TABLE lesson_rules (id TEXT NOT NULL PRIMARY KEY, '
            'student_id TEXT NOT NULL REFERENCES students (id), '
            'weekday INTEGER NOT NULL, start_minutes INTEGER NOT NULL, '
            'duration_minutes INTEGER NOT NULL, updated_at TEXT NOT NULL, '
            'deleted_at TEXT NULL)',
          );
          raw.execute(
            'CREATE TABLE availability_slots (id TEXT NOT NULL PRIMARY KEY, '
            'weekday INTEGER NOT NULL, start_minutes INTEGER NOT NULL, '
            'updated_at TEXT NOT NULL, deleted_at TEXT NULL, '
            'UNIQUE (weekday, start_minutes))',
          );
          raw.execute(
            "INSERT INTO students (id, name, updated_at) VALUES ('s1', 'Ayşe', '$time')",
          );
          raw.execute(
            "INSERT INTO lesson_rules VALUES ('r1', 's1', 2, 1140, 60, '$time', NULL)",
          );
          raw.execute(
            "INSERT INTO availability_slots VALUES ('a1', 4, 1020, '$time', NULL)",
          );
          raw.execute('PRAGMA user_version = 2');
        },
      ),
    );
    addTearDown(db.close);

    expect((await DriftStudentRepository(db).getAll()).single.name, 'Ayşe');
    expect(await DriftLessonRuleRepository(db).getAll(), hasLength(1));
    expect(await DriftAvailabilityRepository(db).getAll(), hasLength(1));
    final repo = DriftLessonExceptionRepository(db);
    await repo.save(cancelled);
    expect(await repo.getAll(), hasLength(1));
  });

  group('Program ekranı', () {
    // Gelecek haftanın salısındaki tek ders üzerinden denenir; böylece
    // testin çalıştığı gün sonucu değiştirmez.
    Future<AppDatabase> open(WidgetTester t, {Size? size}) async {
      t.view.physicalSize = size ?? const Size(1206, 3600);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      await DriftStudentRepository(db).add(Student(id: 's1', name: 'Elif'));
      await DriftLessonRuleRepository(db).add(rule);
      await t.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MyApp(),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Sonraki hafta'));
      await t.pumpAndSettle();
      return db;
    }

    Future<void> choose(WidgetTester t, String item) async {
      await t.ensureVisible(find.byTooltip('Seçenekler'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Seçenekler'));
      await t.pumpAndSettle();
      await t.tap(find.text(item));
      await t.pumpAndSettle();
    }

    testWidgets('İptal edilir, toplamdan düşer, "Geri al" ile döner', (
      t,
    ) async {
      await open(t);
      expect(find.textContaining('1 ders ·'), findsOneWidget);

      await choose(t, 'Bu dersi iptal et');
      expect(find.textContaining('· İptal edildi'), findsOneWidget);
      expect(find.text('Bu hafta ders yok'), findsOneWidget);

      await t.tap(find.text('Geri al'));
      await t.pumpAndSettle();
      expect(find.textContaining('· İptal edildi'), findsNothing);
      expect(find.textContaining('1 ders ·'), findsOneWidget);
    });

    testWidgets('İptal edilen derse telafi saati verilir, asıl saatine döner', (
      t,
    ) async {
      final db = await open(t);
      await choose(t, 'Bu dersi iptal et');
      await choose(t, 'Telafi saati ver');
      expect(find.text('Yeni gün ya da saat seç'), findsOneWidget);

      await t.tap(
        find.byWidgetPredicate(
          (w) => w is ChoiceChip && (w.label as Text).data!.startsWith('Per '),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Yeni saati kaydet'));
      await t.pumpAndSettle();

      expect(find.textContaining('Asıl saati:'), findsOneWidget);
      final saved = await DriftLessonExceptionRepository(db).getAll();
      expect(saved.single.newDate!.weekday, DateTime.thursday);
      expect(saved.single.newStartMinutes, 19 * 60);

      await choose(t, 'Asıl saatine al');
      expect(find.textContaining('Asıl saati:'), findsNothing);
      expect(await DriftLessonExceptionRepository(db).getAll(), isEmpty);
    });

    testWidgets('Küçük telefonda erteleme formu ve kart taşmaz', (t) async {
      await open(t, size: const Size(960, 1704)); // 320 × 568
      await choose(t, 'Bu dersi ertele');
      await t.tap(find.byTooltip('Bir hafta ileri'));
      await t.pumpAndSettle();
      // Bir sonraki hafta aynı saatte bu öğrencinin kendi dersi var.
      expect(find.textContaining('Bu saatte başka ders var'), findsOneWidget);
      await t.ensureVisible(find.text('Yine de kaydet'));
      await t.pumpAndSettle();
      await t.tap(find.text('Yine de kaydet'));
      await t.pumpAndSettle();
      expect(find.text('Bu hafta ders yok'), findsOneWidget);
      await t.tap(find.byTooltip('Sonraki hafta'));
      await t.pumpAndSettle();
      expect(find.textContaining('Asıl saati:'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('Yeni ders formu ertelenmiş dersle çakışmayı gösterir', (
    t,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    // Bugünle aynı gün adına düşen, henüz gelmemiş bir tarih.
    final date = DateTime(today.year, today.month, today.day + 7);
    Future<void> pump(List<LessonException> exceptions) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddLessonSheet(
            students: [Student(id: 's1', name: 'Elif')],
            // Kuralın günü bugünden farklı; yalnızca erteleme çakışabilir.
            existingRules: [rule.copyWith(weekday: today.weekday % 7 + 1)],
            exceptions: exceptions,
          ),
        ),
      ),
    );

    await pump([movedTo(date, 19 * 60 + 30)]);
    expect(find.textContaining('19:30–20:30 (ertelenmiş)'), findsOneWidget);
    expect(find.text('Yine de kaydet'), findsOneWidget);

    await pump([movedTo(date, 20 * 60)]);
    expect(find.textContaining('(ertelenmiş)'), findsNothing);
    expect(find.text('Dersi kaydet'), findsOneWidget);
  });

  testWidgets('Paylaşılan metinde taşınmış dersin saati yer almaz', (t) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await DriftStudentRepository(db).add(Student(id: 's1', name: 'Elif'));
    await DriftLessonRuleRepository(db).add(rule);
    final now = DateTime.now();
    final date = DateTime(now.year, now.month, now.day + 3);
    await DriftLessonExceptionRepository(db).save(movedTo(date, 17 * 60));
    await DriftAvailabilityRepository(db).setOpen([
      (weekday: date.weekday, startMinutes: 17 * 60),
      (weekday: date.weekday, startMinutes: 10 * 60),
    ], true);
    await t.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const MyApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.event_available_outlined).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Boş saatleri paylaş'));
    await t.pumpAndSettle();
    expect(copied, contains('10:00–10:30'));
    expect(copied, isNot(contains('17:00')));
  });
}
