import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/data/database/app_database.dart';
import 'package:ders_takip/data/drift_availability_repository.dart';
import 'package:ders_takip/data/drift_lesson_rule_repository.dart';
import 'package:ders_takip/data/drift_student_repository.dart';
import 'package:ders_takip/data/providers.dart';
import 'package:ders_takip/main.dart';
import 'package:ders_takip/models/lesson_rule.dart';
import 'package:ders_takip/models/student.dart';

void main() {
  late AppDatabase db;
  String? copied;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    copied = null;
  });

  tearDown(() => db.close());

  /// Salı 16:00–19:30 arası 7 slot açar; Elif'in Salı 18:00 60 dk dersi
  /// varsa eklenir. [deleteStudent] ile öğrenci silinmiş sayılır.
  Future<void> seed({bool lesson = false, bool deleteStudent = false}) async {
    await DriftAvailabilityRepository(db).setOpen([
      for (var m = 960; m < 1170; m += 30) (weekday: 2, startMinutes: m),
    ], true);
    if (!lesson) return;
    final elif = Student(name: 'Elif');
    final students = DriftStudentRepository(db);
    await students.add(elif);
    await DriftLessonRuleRepository(db).add(
      LessonRule(
        studentId: elif.id,
        weekday: 2,
        startMinutes: 1080,
        durationMinutes: 60,
      ),
    );
    if (deleteStudent) {
      await students.update(elif.copyWith(deletedAt: DateTime.now().toUtc()));
    }
  }

  /// Uygulamayı açar, Müsaitlik sekmesine geçer; panoya yazılanı yakalar.
  Future<void> pumpApp(WidgetTester t) async {
    t.view.physicalSize = const Size(1200, 2600);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const MyApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.event_available_outlined));
    await t.pumpAndSettle();
  }

  testWidgets('Müsaitlik sekmesi açılır; boş saat yoksa uyarı verir', (
    t,
  ) async {
    await pumpApp(t);
    await t.tap(find.text('Boş saatleri paylaş'));
    await t.pumpAndSettle();
    expect(find.text('Paylaşılacak boş saat yok'), findsOneWidget);
    expect(copied, isNull);
  });

  testWidgets('Boş saatler panoya aralık olarak kopyalanır, ders saati hariç', (
    t,
  ) async {
    await seed(lesson: true);
    await pumpApp(t);
    await t.tap(find.text('Boş saatleri paylaş'));
    await t.pumpAndSettle();
    expect(copied, 'Müsait olduğum saatler:\nSalı: 16:00–18:00, 19:00–19:30');
    expect(find.text('Boş saatler panoya kopyalandı'), findsOneWidget);
  });

  testWidgets('Silinmiş öğrencinin dersi boş saati engellemez', (t) async {
    await seed(lesson: true, deleteStudent: true);
    await pumpApp(t);
    await t.tap(find.text('Boş saatleri paylaş'));
    await t.pumpAndSettle();
    expect(copied, 'Müsait olduğum saatler:\nSalı: 16:00–19:30');
  });
}
