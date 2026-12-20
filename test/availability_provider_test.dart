import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/data/database/app_database.dart';
import 'package:ders_takip/data/providers.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer c;

  ProviderContainer container() {
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    c = container();
  });

  tearDown(() => db.close());

  test('setOpen sonrası provider durumu güncellenir', () async {
    expect(await c.read(availabilityProvider.future), isEmpty);
    await c.read(availabilityProvider.notifier).setOpen([
      (weekday: 5, startMinutes: 600),
    ], true);
    expect(c.read(availabilityProvider).value!.single.key, (
      weekday: 5,
      startMinutes: 600,
    ));
  });
}
