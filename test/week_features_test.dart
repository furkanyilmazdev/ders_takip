import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/data/database/app_database.dart';
import 'package:ders_takip/data/providers.dart';
import 'package:ders_takip/main.dart';
import 'package:ders_takip/utils/turkish_format.dart';

Future<void> _pumpWithSampleData(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1206, 2622);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final db = AppDatabase.forTesting(NativeDatabase.memory());
  addTearDown(db.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const MyApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Örnek verilerle doldur'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Gün şeridinde Pazar\'a dokununca Pazar bölümü görünür olur', (
    tester,
  ) async {
    await _pumpWithSampleData(tester);

    final header = find.text('Pazar');
    final screenHeight = tester.view.physicalSize.height / 3;
    expect(tester.getTopLeft(header).dy, greaterThan(screenHeight));

    // Test ortamında gün şeridi sağ alttaki düğmenin altında kalabiliyor;
    // önce biraz yukarı kaydır.
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -150),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(header).dy, greaterThan(screenHeight));

    await tester.tap(find.text('Paz'));
    await tester.pumpAndSettle();

    final appBarBottom = tester
        .getBottomLeft(
          find
              .descendant(
                of: find.byType(SliverAppBar),
                matching: find.byType(Material),
              )
              .first,
        )
        .dy;
    final headerTop = tester.getTopLeft(header).dy;
    expect(headerTop, lessThan(screenHeight));
    expect(headerTop, greaterThanOrEqualTo(appBarBottom - 1));
  });

  testWidgets('Çakışan saat seçilince uyarı ve "Yine de kaydet" çıkar', (
    tester,
  ) async {
    await _pumpWithSampleData(tester);

    await tester.tap(find.text('Ders ekle'));
    await tester.pumpAndSettle();

    // Form bugün 19:00 ile açılır; örnek veride bugün 19:00'da Ayşe'nin
    // dersi var, yani hemen çakışma uyarısı görünmeli.
    expect(find.textContaining('Bu saatte başka ders var'), findsOneWidget);
    expect(find.textContaining('Ayşe Demir · 19:00–20:00'), findsOneWidget);
    expect(find.text('Yine de kaydet'), findsOneWidget);

    // Ertesi güne geçince (Mert 17:30–19:00) çakışma kalkar.
    final tomorrow = DateTime.now().weekday % 7 + 1;
    await tester.tap(
      find.widgetWithText(ChoiceChip, weekdayShortName(tomorrow)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Bu saatte başka ders var'), findsNothing);
    expect(find.text('Dersi kaydet'), findsOneWidget);
  });

  testWidgets('Küçük telefonda ekranlar ve öğrenci detayı taşmaz', (
    tester,
  ) async {
    await _pumpWithSampleData(tester);
    tester.view.physicalSize = const Size(960, 1704); // 320 × 568
    await tester.pumpAndSettle();
    // Hem sıradaki haftanın hem geçen haftanın (bitmiş dersler) görünümü.
    await tester.tap(find.byTooltip('Önceki hafta'));
    await tester.pumpAndSettle();
    expect(find.text('Geçen Hafta'), findsOneWidget);
    expect(find.textContaining('Tamamlandı'), findsWidgets);

    await tester.tap(find.byIcon(Icons.people_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ayşe Demir').last);
    await tester.pumpAndSettle();
    expect(find.text('Haftalık dersler'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
