import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/main.dart';

void main() {
  testWidgets('Uygulama program sekmesiyle açılır, öğrenciler sekmesine geçilir', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    await tester.pumpAndSettle();

    expect(find.text('Bu Hafta'), findsWidgets);
    expect(find.text('Programın boş'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.people_outline));
    await tester.pumpAndSettle();

    expect(find.text('Henüz öğrenci yok'), findsOneWidget);
  });
}
