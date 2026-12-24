import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/data/database/app_database.dart';
import 'package:ders_takip/data/drift_availability_repository.dart';
import 'package:ders_takip/data/drift_lesson_rule_repository.dart';
import 'package:ders_takip/data/drift_student_repository.dart';
import 'package:ders_takip/data/providers.dart';
import 'package:ders_takip/models/lesson_rule.dart';
import 'package:ders_takip/models/student.dart';
import 'package:ders_takip/screens/availability_screen.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  /// Ekranı bellek içi veritabanıyla açar. Tablonun tamamı sığsın diye
  /// test görüntüsü uzun tutulur.
  Future<void> pumpScreen(WidgetTester t, {bool withLesson = false}) async {
    t.view.physicalSize = const Size(1200, 3200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);

    if (withLesson) {
      final elif = Student(name: 'Elif');
      await DriftStudentRepository(db).add(elif);
      await DriftLessonRuleRepository(db).add(
        LessonRule(
          studentId: elif.id,
          weekday: 2,
          startMinutes: 1080,
          durationMinutes: 60,
        ),
      );
    }

    await t.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: AvailabilityScreen()),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('Başlık ve gün sütunları görünür', (t) async {
    await pumpScreen(t);
    expect(find.text('Müsaitlik'), findsOneWidget);
    expect(find.text('Pzt'), findsOneWidget);
    expect(find.text('Paz'), findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);
    expect(find.text('22:00'), findsOneWidget);
  });

  testWidgets('Kapalı kutuya dokununca müsait olur, tekrar dokununca kapanır', (
    t,
  ) async {
    await pumpScreen(t);
    await t.tap(find.bySemanticsLabel('Salı 16:00 kapalı'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Salı 16:00 müsait'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Salı 16:00 müsait'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Salı 16:00 kapalı'), findsOneWidget);
  });

  testWidgets(
    'Ders olan kutu yeşil etiketli; dokunmak durumu değiştirmez, dersi gösterir',
    (t) async {
      await pumpScreen(t, withLesson: true);
      expect(find.bySemanticsLabel('Salı 18:30 ders: Elif'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('Salı 18:00 ders: Elif'));
      await t.pumpAndSettle();
      expect(find.text('Salı 18:00–19:00 · Elif'), findsOneWidget);
      expect(await DriftAvailabilityRepository(db).getAll(), isEmpty);
    },
  );

  testWidgets('Dar ekranda tablo taşmadan çizilir', (t) async {
    await pumpScreen(t, withLesson: true);
    t.view.physicalSize = const Size(640, 1136);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.bySemanticsLabel('Salı 18:00 ders: Elif'), findsOneWidget);
  });

  testWidgets('Silinmiş öğrencinin dersi kutuyu doldurmaz', (t) async {
    final elif = Student(name: 'Elif');
    await DriftStudentRepository(db).add(elif);
    await DriftLessonRuleRepository(db).add(
      LessonRule(
        studentId: elif.id,
        weekday: 2,
        startMinutes: 1080,
        durationMinutes: 60,
      ),
    );
    await DriftStudentRepository(db)
        .update(elif.copyWith(deletedAt: DateTime.now().toUtc()));
    await pumpScreen(t);

    expect(find.bySemanticsLabel('Salı 18:00 kapalı'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Salı 18:00 kapalı'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Salı 18:00 müsait'), findsOneWidget);
  });

  testWidgets(
    'Kutuların üstünden dikey sürükleyince ekran kayar, kutu değişmez',
    (t) async {
      await pumpScreen(t);
      t.view.physicalSize = const Size(780, 1400);
      await t.pumpAndSettle();
      final cell = find.bySemanticsLabel('Salı 11:00 kapalı');
      final before = t.getTopLeft(cell).dy;
      await t.drag(cell, const Offset(0, -200));
      await t.pumpAndSettle();
      expect(t.getTopLeft(cell).dy, lessThan(before));
      // Gün başlıkları kaydırınca da ekranda kalır.
      expect(find.text('Pzt').hitTestable(), findsOneWidget);
      expect(await DriftAvailabilityRepository(db).getAll(), isEmpty);
    },
  );

  testWidgets('Yatay sürükleme hiçbir kutuyu değiştirmez', (t) async {
    await pumpScreen(t);
    await t.drag(
      find.bySemanticsLabel('Salı 11:00 kapalı'),
      const Offset(250, 0),
    );
    await t.pumpAndSettle();
    expect(await DriftAvailabilityRepository(db).getAll(), isEmpty);
  });

  testWidgets('Kayıt bitmeden ikinci dokunuş kutuyu geri kapatır', (t) async {
    await pumpScreen(t);
    final cell = t.getCenter(find.bySemanticsLabel('Salı 17:00 kapalı'));
    await t.tapAt(cell);
    await t.tapAt(cell);
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Salı 17:00 kapalı'), findsOneWidget);
    expect(await DriftAvailabilityRepository(db).getAll(), isEmpty);
  });

  testWidgets('Özet, ders olan saatleri saymadan boş süreyi gösterir', (
    t,
  ) async {
    await pumpScreen(t, withLesson: true);
    expect(find.text('Henüz müsait saat yok'), findsOneWidget);
    // 18:00 kutusu müsait işaretli olsa da ders olduğu için sayılmaz.
    await DriftAvailabilityRepository(db)
        .setOpen([(weekday: 2, startMinutes: 1080)], true);
    for (final label in [
      'Salı 17:00 kapalı',
      'Salı 17:30 kapalı',
      'Cuma 10:00 kapalı',
    ]) {
      await t.tap(find.bySemanticsLabel(label));
      await t.pumpAndSettle();
    }
    expect(find.text('1 sa 30 dk boş'), findsOneWidget);
    expect(find.text('Haftada 2 gün müsaitsin'), findsOneWidget);
  });
}
