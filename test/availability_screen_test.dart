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
    t.view.physicalSize = const Size(1200, 2600);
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
    expect(find.text('22:30'), findsOneWidget);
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

  testWidgets('Sürükleyince geçilen kutular müsait olur, dolu kutu atlanır', (
    t,
  ) async {
    await pumpScreen(t, withLesson: true);
    // Salı 17:00'dan Salı 19:00'a dikey sürükle
    // (17:00, 17:30, [18:00, 18:30 dolu], 19:00)
    final from = t.getCenter(find.bySemanticsLabel('Salı 17:00 kapalı'));
    final to = t.getCenter(find.bySemanticsLabel('Salı 19:00 kapalı'));
    await t.dragFrom(from, to - from);
    await t.pumpAndSettle();
    final keys = (await DriftAvailabilityRepository(
      db,
    ).getAll()).map((s) => s.startMinutes).toSet();
    expect(keys, {1020, 1050, 1140});
    expect(find.bySemanticsLabel('Salı 19:00 müsait'), findsOneWidget);
  });

  testWidgets('Müsait kutudan başlayan sürükleme geçtiği kutuları kapatır', (
    t,
  ) async {
    await pumpScreen(t);
    await t.tap(find.bySemanticsLabel('Pazartesi 10:00 kapalı'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Pazartesi 10:30 kapalı'));
    await t.pumpAndSettle();
    final from = t.getCenter(find.bySemanticsLabel('Pazartesi 10:00 müsait'));
    final to = t.getCenter(find.bySemanticsLabel('Pazartesi 11:00 kapalı'));
    await t.dragFrom(from, to - from);
    await t.pumpAndSettle();
    expect(await DriftAvailabilityRepository(db).getAll(), isEmpty);
  });

  testWidgets('Dolu kutudan başlayan sürükleme hiçbir şeyi değiştirmez', (
    t,
  ) async {
    await pumpScreen(t, withLesson: true);
    final from = t.getCenter(find.bySemanticsLabel('Salı 18:00 ders: Elif'));
    final to = t.getCenter(find.bySemanticsLabel('Salı 20:00 kapalı'));
    await t.dragFrom(from, to - from);
    await t.pumpAndSettle();
    expect(await DriftAvailabilityRepository(db).getAll(), isEmpty);
  });

  testWidgets('Saat sütunundan sürükleyince tablo kayar', (t) async {
    await pumpScreen(t);
    // Küçük ekranda son satır başta görünmez.
    t.view.physicalSize = const Size(1200, 1200);
    await t.pumpAndSettle();
    final before = t.getTopLeft(find.text('22:30')).dy;
    await t.drag(find.text('12:00'), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('22:30')).dy, lessThan(before));
    expect(await DriftAvailabilityRepository(db).getAll(), isEmpty);
  });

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
    final from = t.getCenter(find.bySemanticsLabel('Salı 17:30 kapalı'));
    final to = t.getCenter(find.bySemanticsLabel('Salı 18:30 kapalı'));
    await t.dragFrom(from, to - from);
    await t.pumpAndSettle();
    final keys = (await DriftAvailabilityRepository(
      db,
    ).getAll()).map((s) => s.startMinutes).toSet();
    expect(keys, {1050, 1080, 1110});
  });

  testWidgets(
    'Kayıt bitmeden dokunulan boyalı kutu ekrandaki duruma göre kapanır',
    (t) async {
      await pumpScreen(t);
      final from = t.getCenter(find.bySemanticsLabel('Salı 17:00 kapalı'));
      final to = t.getCenter(find.bySemanticsLabel('Salı 18:00 kapalı'));
      // Kayıt tamamlanmadan (pumpAndSettle yok) boyalı kutuya dokun.
      final middle = t.getCenter(find.bySemanticsLabel('Salı 17:30 kapalı'));
      await t.dragFrom(from, to - from);
      await t.tapAt(middle);
      await t.pumpAndSettle();
      final keys = (await DriftAvailabilityRepository(
        db,
      ).getAll()).where((s) => s.deletedAt == null).map((s) => s.startMinutes);
      expect(keys.toSet(), {1020, 1080});
      expect(find.bySemanticsLabel('Salı 17:30 kapalı'), findsOneWidget);
    },
  );

  testWidgets(
    'Kaydırılmış tabloda görünür alanın üstüne sürüklemek gizli kutuları boyamaz',
    (t) async {
      await pumpScreen(t);
      t.view.physicalSize = const Size(1200, 1200);
      await t.pumpAndSettle();
      await t.drag(find.text('12:00'), const Offset(0, -300));
      await t.pumpAndSettle();
      // Kaydırma 300: ilk görünen satır 12:30 (750 dk).
      final from = t.getCenter(find.bySemanticsLabel('Pazartesi 15:00 kapalı'));
      await t.dragFrom(from, const Offset(0, -500));
      await t.pumpAndSettle();
      final keys = (await DriftAvailabilityRepository(
        db,
      ).getAll()).map((s) => s.startMinutes);
      expect(keys, isNotEmpty);
      expect(keys.where((m) => m < 750), isEmpty);
    },
  );
}
