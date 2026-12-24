import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/utils/meet_link.dart';

void main() {
  const link = 'https://meet.google.com/abc-defg-hij';
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');

  /// Linki açan düğmeye basar; [launch] telefonun yanıtını taklit eder.
  Future<({List<String> launched, String? copied})> tapLink(
    WidgetTester t,
    Future<Object?> Function() launch,
  ) async {
    final launched = <String>[];
    String? copied;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) {
      if (call.method != 'launch') return Future.value(true);
      launched.add((call.arguments as Map)['url'] as String);
      return launch();
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(launcher, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openMeetLink(context, link),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    return (launched: launched, copied: copied);
  }

  testWidgets('Link açılırsa panoya dokunulmaz', (t) async {
    final result = await tapLink(t, () async => true);
    expect(result.launched, [link]);
    expect(result.copied, isNull);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Link açılamazsa panoya kopyalanır', (t) async {
    final result = await tapLink(t, () async => false);
    expect(result.copied, link);
    expect(find.text('Link açılamadı, panoya kopyalandı'), findsOneWidget);
  });

  testWidgets('Açarken hata olursa da panoya kopyalanır', (t) async {
    final result = await tapLink(
      t,
      () async => throw PlatformException(code: 'hata'),
    );
    expect(result.copied, link);
  });
}
