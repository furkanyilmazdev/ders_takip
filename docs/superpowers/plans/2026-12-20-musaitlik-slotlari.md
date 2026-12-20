# Müsaitlik Slotları (Aşama A) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Öğretmenin haftalık müsaitliğini 30 dakikalık slotlardan oluşan bir tabloda işaretleyip boş saatleri metin olarak panoya kopyalayabildiği "Müsaitlik" sekmesi.

**Architecture:** Her müsait slot `AvailabilitySlots` Drift tablosunda ayrı bir satır (yumuşak silmeli, `(weekday, startMinutes)` tekil). Dolu/boş hesabı ve paylaşım metni `lib/logic/availability.dart` içinde saf fonksiyonlar. Ekran, mevcut `lessonRulesProvider` ile yeni `availabilityProvider`'ı birleştirip tabloyu çizer.

**Tech Stack:** Flutter, Dart, flutter_riverpod 3, drift 2 (+ drift_dev/build_runner), flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-20-musaitlik-slotlari-design.md`

## Global Constraints

- Yeni paket eklenmez (`pubspec.yaml` bağımlılıkları değişmez).
- Modeller `id` (uuid v4), `updatedAt` (UTC), `deletedAt` (nullable, yumuşak silme) desenini izler.
- Slot uzunluğu 30 dk; tablo 08:00–23:00 → başlangıçlar 480, 510, …, 1350 (30 slot).
- Uç uca değme çakışma değildir (mevcut `findConflicts` kuralı).
- Renkler: ders var = `Color(0xFF43A047)` (yeşil), müsait = `Color(0xFF8C9EFF)` (açık tema mavisi), kapalı = gri/boş.
- Arayüz metinleri Türkçe; gün adları `weekdayLong`/`weekdayShort`, saatler `formatMinutes` (`lib/utils/turkish_format.dart`).
- Mevcut 18 test geçmeye devam eder: `flutter test`.
- Kod yorumları ve test adları mevcut dosyalardaki gibi Türkçe.

## Review Focus

1. Uygulamayı daha önce kullanan biri güncelleyince (şema 1 → 2) öğrenci ve dersleri kaybolmamalı. → Task 1 göç testi.
2. Slotla hizasız dersler (19:15 başlangıç, 45 dk) doğru slotları doldurmalı, komşu slotu boşuna doldurmamalı. → Task 2 testleri.
3. Silinmiş ders (`deletedAt` dolu) slotu doldurmamalı; ders silinince kutu yeniden müsait görünmeli. → Task 2 testi.
4. Kapat → yeniden aç aynı satırı geri getirmeli; tekil kısıt yüzünden hata atmamalı. → Task 1 testi.
5. Dolu kutunun üzerinden sürükleme/dokunma müsaitlik kaydını değiştirmemeli. → Task 4 testi.

---

### Task 1: Veri katmanı (model, tablo, göç, depolar)

**Files:**
- Create: `lib/models/availability_slot.dart`
- Create: `lib/data/availability_repository.dart`
- Create: `lib/data/drift_availability_repository.dart`
- Create: `lib/data/in_memory_availability_repository.dart`
- Modify: `lib/data/database/app_database.dart` (yeni tablo, `schemaVersion` 2, `onUpgrade`)
- Regenerate: `lib/data/database/app_database.g.dart`
- Test: `test/availability_repository_test.dart`

**Interfaces:**
- Produces:
  - `typedef SlotKey = ({int weekday, int startMinutes});` (`availability_slot.dart` içinde)
  - `class AvailabilitySlot { final String id; final int weekday; final int startMinutes; final DateTime updatedAt; final DateTime? deletedAt; SlotKey get key; AvailabilitySlot copyWith({DateTime? deletedAt, bool clearDeletedAt = false}); }` — kurucu `LessonRule` gibi (`id`/`updatedAt` verilmezse üretilir).
  - `abstract class AvailabilityRepository { Future<List<AvailabilitySlot>> getAll(); Future<void> setOpen(List<SlotKey> keys, bool open); }` — `getAll` yalnızca silinmemişleri döner.
  - `class DriftAvailabilityRepository implements AvailabilityRepository { DriftAvailabilityRepository(AppDatabase db); }`
  - `class InMemoryAvailabilityRepository implements AvailabilityRepository`
  - Drift: `@DataClassName('AvailabilitySlotRow') class AvailabilitySlots extends Table` — `id` (PK), `weekday`, `startMinutes`, `updatedAt`, `deletedAt` nullable; `uniqueKeys => [{weekday, startMinutes}]`.

- [ ] **Step 1: Write the failing tests** (`test/availability_repository_test.dart`, `AppDatabase.forTesting(NativeDatabase.memory())` ile, `drift_repository_test.dart` gibi)

```dart
test('Açılan slotlar geri okunur', () async {
  await repo.setOpen([(weekday: 2, startMinutes: 960), (weekday: 2, startMinutes: 990)], true);
  final all = await repo.getAll();
  expect(all.map((s) => s.key).toSet(), {(weekday: 2, startMinutes: 960), (weekday: 2, startMinutes: 990)});
  expect(all.every((s) => s.updatedAt.isUtc), isTrue);
});

test('Kapatılan slot listeden çıkar', () async {
  await repo.setOpen([(weekday: 2, startMinutes: 960)], true);
  await repo.setOpen([(weekday: 2, startMinutes: 960)], false);
  expect(await repo.getAll(), isEmpty);
});

test('Kapat sonra yeniden aç aynı satırı (aynı id) geri getirir', () async {
  await repo.setOpen([(weekday: 3, startMinutes: 1020)], true);
  final firstId = (await repo.getAll()).single.id;
  await repo.setOpen([(weekday: 3, startMinutes: 1020)], false);
  await repo.setOpen([(weekday: 3, startMinutes: 1020)], true);
  expect((await repo.getAll()).single.id, firstId);
  final rowCount = await db.select(db.availabilitySlots).get();
  expect(rowCount, hasLength(1));
});

test('Zaten açık slotu yeniden açmak hata atmaz, kopya oluşturmaz', () async {
  await repo.setOpen([(weekday: 1, startMinutes: 480)], true);
  await repo.setOpen([(weekday: 1, startMinutes: 480)], true);
  expect(await repo.getAll(), hasLength(1));
});

test('Şema 1 veritabanı 2ye yükseltilince eski veriler korunur', () async {
  // NativeDatabase.memory(setup: (raw) { ... }) içinde v1 tablolarını
  // (students, lesson_rules — app_database.g.dart'taki CREATE ifadeleriyle aynı)
  // oluştur, bir öğrenci + bir ders ekle, `PRAGMA user_version = 1` çalıştır.
  // Sonra AppDatabase.forTesting ile aç.
  expect((await DriftStudentRepository(oldDb).getAll()).single.name, 'Ayşe');
  expect(await DriftLessonRuleRepository(oldDb).getAll(), hasLength(1));
  expect(await DriftAvailabilityRepository(oldDb).getAll(), isEmpty);
});
```

Aynı ilk dört testi `InMemoryAvailabilityRepository` için de bir `group` ile çalıştır (göç testi hariç).

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/availability_repository_test.dart`
Expected: FAIL (derleme hatası: `AvailabilitySlot` / `availabilitySlots` tanımlı değil)

- [ ] **Step 3: Implement model, tablo ve depolar**

`AppDatabase`: `tables: [Students, LessonRules, AvailabilitySlots]`, `schemaVersion => 2`, `MigrationStrategy`'ye `onCreate: (m) => m.createAll()` ve `onUpgrade: (m, from, to) async { if (from < 2) await m.createTable(availabilitySlots); }` ekle; mevcut `beforeOpen` kalır.

`DriftAvailabilityRepository.setOpen`: `_db.transaction` içinde her anahtar için `(weekday, startMinutes)` ile satırı ara (silinmiş olanlar dahil). `open == true`: satır yoksa ekle; varsa ve silinmişse `deletedAt = null`, `updatedAt = şimdi (UTC)` yap; zaten açıksa dokunma. `open == false`: satır açıksa `deletedAt = updatedAt = şimdi (UTC)`; yoksa ya da zaten silinmişse dokunma.

Ardından: `dart run build_runner build --delete-conflicting-outputs`

- [ ] **Step 4: Run to verify pass**

Run: `flutter test`
Expected: tüm testler PASS (eski 18 + yeniler)

- [ ] **Step 5: Commit**

```bash
git add lib/models/availability_slot.dart lib/data/availability_repository.dart lib/data/drift_availability_repository.dart lib/data/in_memory_availability_repository.dart lib/data/database/app_database.dart lib/data/database/app_database.g.dart test/availability_repository_test.dart
git commit -m "Add availability slots table, migration and repositories"
```

---

### Task 2: Dolu/boş hesabı ve paylaşım metni

**Files:**
- Create: `lib/logic/availability.dart`
- Test: `test/availability_logic_test.dart`

**Interfaces:**
- Consumes: `AvailabilitySlot`, `SlotKey` (Task 1); `LessonRule` (mevcut).
- Produces:
  - `const int slotLengthMinutes = 30; const int gridStartMinutes = 480; const int gridEndMinutes = 1380;`
  - `List<int> get gridSlotStarts` → `[480, 510, …, 1350]`
  - `LessonRule? lessonAt(List<LessonRule> rules, int weekday, int slotStart)` — slotla kesişen ilk silinmemiş ders (startMinutes'e göre en erken), yoksa `null`.
  - `typedef FreeRange = ({int weekday, int startMinutes, int endMinutes});`
  - `List<FreeRange> freeRanges(List<AvailabilitySlot> slots, List<LessonRule> rules)` — gün, sonra saate göre sıralı; ardışık, açık ve dolu olmayan slotlar birleşir. Silinmiş slotlar yok sayılır.
  - `String? formatShareText(List<FreeRange> ranges)` — boşsa `null`.

- [ ] **Step 1: Write the failing tests**

```dart
// yardımcı: rule(weekday, start, duration) ve slot(weekday, start) üreten küçük fonksiyonlar

test('gridSlotStarts 08:00–22:30 arası 30 slot', () {
  expect(gridSlotStarts.first, 480);
  expect(gridSlotStarts.last, 1350);
  expect(gridSlotStarts, hasLength(30));
});

test('45 dk ders 18:00 ve 18:30 slotlarını doldurur, 19:00u doldurmaz', () {
  final r = [rule(2, 1080, 45)];
  expect(lessonAt(r, 2, 1080), isNotNull);
  expect(lessonAt(r, 2, 1110), isNotNull);
  expect(lessonAt(r, 2, 1140), isNull);
});

test('19:15 başlayan ders 19:00 ve 19:30 slotlarını doldurur', () {
  final r = [rule(4, 1155, 60)];
  expect(lessonAt(r, 4, 1140), isNotNull);
  expect(lessonAt(r, 4, 1170), isNotNull);
  expect(lessonAt(r, 4, 1200), isNotNull);
  expect(lessonAt(r, 4, 1230), isNull);
});

test('Uç uca değme dolu sayılmaz; başka gün etkilenmez', () {
  final r = [rule(2, 1080, 60)]; // 18:00–19:00
  expect(lessonAt(r, 2, 1050), isNull); // 17:30–18:00
  expect(lessonAt(r, 3, 1080), isNull);
});

test('Silinmiş ders slotu doldurmaz', () {
  final r = [rule(2, 1080, 60).copyWith(deletedAt: DateTime.now().toUtc())];
  expect(lessonAt(r, 2, 1080), isNull);
});

test('Ardışık açık slotlar birleşir, dolu slot aralığı böler', () {
  final slots = [for (final s in [960, 990, 1020, 1050, 1080, 1110, 1140]) slot(2, s)];
  final ranges = freeRanges(slots, [rule(2, 1080, 60)]);
  expect(ranges, [
    (weekday: 2, startMinutes: 960, endMinutes: 1080),
    (weekday: 2, startMinutes: 1140, endMinutes: 1170),
  ]);
});

test('Paylaşım metni günleri Pazartesiden sıralar, boş günleri yazmaz', () {
  final text = formatShareText([
    (weekday: 4, startMinutes: 1020, endMinutes: 1140),
    (weekday: 2, startMinutes: 960, endMinutes: 1080),
    (weekday: 2, startMinutes: 1140, endMinutes: 1230),
  ]);
  expect(text, 'Müsait olduğum saatler:\n'
      'Salı: 16:00–18:00, 19:00–20:30\n'
      'Perşembe: 17:00–19:00');
});

test('Boş aralık listesinde paylaşım metni null', () {
  expect(formatShareText([]), isNull);
});
```

Not: aralık ayıracı `–` (en dash, U+2013), metnin satırları `\n` ile birleşir, sonda satır sonu yok.

- [ ] **Step 2: Run to verify failure**

Run: `flutter test test/availability_logic_test.dart`
Expected: FAIL (derleme hatası: `lessonAt` tanımlı değil)

- [ ] **Step 3: Implement** `lib/logic/availability.dart` (yalnızca saf Dart; Flutter importu yok). `formatShareText` girişi kendisi gün/saat sırasına dizer.

- [ ] **Step 4: Run to verify pass**

Run: `flutter test test/availability_logic_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/logic/availability.dart test/availability_logic_test.dart
git commit -m "Add free range calculation and share text for availability"
```

---

### Task 3: Provider

**Files:**
- Modify: `lib/data/providers.dart`
- Test: `test/availability_provider_test.dart`

**Interfaces:**
- Consumes: `AvailabilityRepository`, `DriftAvailabilityRepository`, `SlotKey` (Task 1).
- Produces:
  - `final availabilityRepositoryProvider = Provider<AvailabilityRepository>(...)` — `DriftAvailabilityRepository(ref.watch(databaseProvider))`.
  - `class AvailabilityNotifier extends AsyncNotifier<List<AvailabilitySlot>> { Future<void> setOpen(List<SlotKey> keys, bool open); }` — depoya yazar, sonra `state = AsyncData(await repo.getAll())` (`LessonRulesNotifier` deseni).
  - `final availabilityProvider = AsyncNotifierProvider<AvailabilityNotifier, List<AvailabilitySlot>>(AvailabilityNotifier.new);`

- [ ] **Step 1: Write the failing test** (`ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)])`)

```dart
test('setOpen sonrası provider durumu güncellenir', () async {
  final c = container();
  expect(await c.read(availabilityProvider.future), isEmpty);
  await c.read(availabilityProvider.notifier).setOpen([(weekday: 5, startMinutes: 600)], true);
  expect(c.read(availabilityProvider).value!.single.key, (weekday: 5, startMinutes: 600));
});
```

- [ ] **Step 2: Run to verify failure** — `flutter test test/availability_provider_test.dart` → FAIL (`availabilityProvider` tanımlı değil)
- [ ] **Step 3: Implement** in `lib/data/providers.dart`, ders kuralları bölümünün altına `// --- Müsaitlik` başlığıyla.
- [ ] **Step 4: Run to verify pass** — aynı komut → PASS
- [ ] **Step 5: Commit**

```bash
git add lib/data/providers.dart test/availability_provider_test.dart
git commit -m "Add availability provider"
```

---

### Task 4: Müsaitlik tablosu ekranı

**Files:**
- Create: `lib/screens/availability_screen.dart`
- Modify: `lib/theme/app_theme.dart` (renk sabitleri)
- Test: `test/availability_screen_test.dart`

**Interfaces:**
- Consumes: `availabilityProvider`, `lessonRulesProvider`, `studentsProvider`; `gridSlotStarts`, `lessonAt` (Task 2).
- Produces:
  - `AppTheme.lessonSlotColor = Color(0xFF43A047)`, `AppTheme.openSlotColor = Color(0xFF8C9EFF)`
  - `class AvailabilityScreen extends ConsumerStatefulWidget` — başlık "Müsaitlik".
  - Her hücre `Semantics(label: ...)` taşır; testler ve erişilebilirlik bu etikete dayanır:
    - müsait: `'Salı 16:00 müsait'`
    - kapalı: `'Salı 16:00 kapalı'`
    - ders: `'Salı 18:00 ders: Elif'` (öğrenci adı `studentsProvider`'dan; bulunamazsa yalnızca `'Salı 18:00 ders'`)

Düzen ve davranış (spec "Ekran" bölümü):
- Üstte sabit başlık satırı: boş köşe + `weekdayShort` ile 7 gün. Altında tek bir `SingleChildScrollView(controller: _scroll, physics: NeverScrollableScrollPhysics())` içinde `Row(saat sütunu, tablo)`.
- Satır yüksekliği sabit `const double _rowHeight = 32;` saat etiketleri `formatMinutes`.
- **Kaydırma yalnızca saat sütunundan:** saat sütununu saran `GestureDetector(onVerticalDragUpdate: (d) => _scroll.jumpTo((_scroll.offset - d.delta.dy).clamp(0, _scroll.position.maxScrollExtent)))`.
- **Tablo hareketleri** tek `GestureDetector` ile (tablonun tamamını sarar); hücre, yerel konumdan `sütun = dx ~/ hücreGenişliği`, `satır = dy ~/ _rowHeight` ile bulunur:
  - `onTapUp`: dolu hücre → `SnackBar('<Gün> <HH:MM>–<HH:MM> · <Öğrenci>')` (dersin kendi başlangıç–bitişi), durum değişmez. Değilse `setOpen([key], !açıkMı)`.
  - `onPanStart`: başlangıç hücresi dolu değilse `_paintMode = !açıkMı`, `_pending = {key}`; doluysa `_paintMode = null` (bu sürükleme hiçbir şey yapmaz).
  - `onPanUpdate`: `_paintMode != null` ise, dolu olmayan yeni hücreleri `_pending`'e ekle, `setState`.
  - `onPanEnd`: `setOpen(_pending.toList(), _paintMode!)`, sonra `_pending` temizlenir.
  - Gösterim: hücre `_pending` içindeyse `_paintMode` durumunda, değilse kayıtlı durumda çizilir; dolu hücre her zaman yeşil.

- [ ] **Step 1: Write the failing tests** (`ProviderScope` + bellek içi `db`, `MaterialApp(home: AvailabilityScreen())`; ders için önce `DriftStudentRepository`/`DriftLessonRuleRepository` ile Elif ve Salı 18:00 60 dk ders eklenir)

```dart
testWidgets('Kapalı kutuya dokununca müsait olur, tekrar dokununca kapanır', (t) async {
  await pumpScreen(t);
  await t.tap(find.bySemanticsLabel('Salı 16:00 kapalı'));
  await t.pumpAndSettle();
  expect(find.bySemanticsLabel('Salı 16:00 müsait'), findsOneWidget);
  await t.tap(find.bySemanticsLabel('Salı 16:00 müsait'));
  await t.pumpAndSettle();
  expect(find.bySemanticsLabel('Salı 16:00 kapalı'), findsOneWidget);
});

testWidgets('Ders olan kutu yeşil etiketli; dokunmak durumu değiştirmez, dersi gösterir', (t) async {
  await pumpScreen(t, withLesson: true);
  await t.tap(find.bySemanticsLabel('Salı 18:00 ders: Elif'));
  await t.pumpAndSettle();
  expect(find.text('Salı 18:00–19:00 · Elif'), findsOneWidget);
  expect(await DriftAvailabilityRepository(db).getAll(), isEmpty);
});

testWidgets('Sürükleyince geçilen kutular müsait olur, dolu kutu atlanır', (t) async {
  await pumpScreen(t, withLesson: true);
  // Salı 17:00'dan Salı 19:00'a dikey sürükle (17:00, 17:30, [18:00, 18:30 dolu], 19:00)
  final from = t.getCenter(find.bySemanticsLabel('Salı 17:00 kapalı'));
  final to = t.getCenter(find.bySemanticsLabel('Salı 19:00 kapalı'));
  await t.dragFrom(from, to - from);
  await t.pumpAndSettle();
  final keys = (await DriftAvailabilityRepository(db).getAll()).map((s) => s.startMinutes).toSet();
  expect(keys, {1020, 1050, 1140});
});
```

Test görüntü boyutunu tablo sığacak şekilde büyüt (`t.view.physicalSize`), ya da hedef hücrelere saat sütunundan kaydırarak ulaş.

- [ ] **Step 2: Run to verify failure** — `flutter test test/availability_screen_test.dart` → FAIL (`AvailabilityScreen` tanımlı değil)
- [ ] **Step 3: Implement** `AvailabilityScreen` ve renk sabitleri.
- [ ] **Step 4: Run to verify pass** — aynı komut → PASS; ardından `flutter analyze` → `No issues found!`
- [ ] **Step 5: Commit**

```bash
git add lib/screens/availability_screen.dart lib/theme/app_theme.dart test/availability_screen_test.dart
git commit -m "Add weekly availability grid screen"
```

---

### Task 5: Sekme ve paylaşım

**Files:**
- Modify: `lib/screens/home_shell.dart`
- Modify: `lib/screens/availability_screen.dart` (paylaşım fonksiyonu)
- Test: `test/availability_share_test.dart`; `test/widget_test.dart` (mevcut test hâlâ geçmeli)

**Interfaces:**
- Consumes: `AvailabilityScreen` (Task 4); `freeRanges`, `formatShareText` (Task 2); `availabilityProvider`, `lessonRulesProvider`.
- Produces: `Future<void> shareFreeSlots(BuildContext context, WidgetRef ref)` (`availability_screen.dart`).

Davranış:
- `HomeShell`: `IndexedStack` çocuklarına `AvailabilityScreen()` (indeks 2); `NavigationDestination(icon: Icons.event_available_outlined, selectedIcon: Icons.event_available, label: 'Müsaitlik')`.
- İndeks 2 için FAB: `FloatingActionButton.extended(heroTag: 'share-free', icon: Icon(Icons.copy), label: Text('Boş saatleri paylaş'), onPressed: () => shareFreeSlots(context, ref))`.
- `shareFreeSlots`: metin `null` ise SnackBar `'Paylaşılacak boş saat yok'`; değilse `Clipboard.setData` ve SnackBar `'Boş saatler panoya kopyalandı'` (`copyMeetLink` deseni: önce `hideCurrentSnackBar`).

- [ ] **Step 1: Write the failing tests** (`MyApp` ile, bellek içi `db`; panoyu yakalamak için `t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, ...)` ile `Clipboard.setData` çağrısının `text` argümanını kaydet)

```dart
testWidgets('Müsaitlik sekmesi açılır; boş saat yoksa uyarı verir', (t) async {
  await pumpApp(t);
  await t.tap(find.text('Müsaitlik'));
  await t.pumpAndSettle();
  await t.tap(find.text('Boş saatleri paylaş'));
  await t.pumpAndSettle();
  expect(find.text('Paylaşılacak boş saat yok'), findsOneWidget);
  expect(copied, isNull);
});

testWidgets('Boş saatler panoya aralık olarak kopyalanır, ders saati hariç', (t) async {
  // önce depoya: Salı 16:00–19:30 arası 7 slot açık + Elif Salı 18:00 60 dk dersi
  await pumpApp(t);
  await t.tap(find.text('Müsaitlik'));
  await t.pumpAndSettle();
  await t.tap(find.text('Boş saatleri paylaş'));
  await t.pumpAndSettle();
  expect(copied, 'Müsait olduğum saatler:\nSalı: 16:00–18:00, 19:00–19:30');
  expect(find.text('Boş saatler panoya kopyalandı'), findsOneWidget);
});
```

- [ ] **Step 2: Run to verify failure** — `flutter test test/availability_share_test.dart` → FAIL (`'Müsaitlik'` metni bulunamadı)
- [ ] **Step 3: Implement** sekmeyi ve `shareFreeSlots`'u.
- [ ] **Step 4: Run to verify pass** — `flutter test` → tümü PASS; `flutter analyze` → `No issues found!`
- [ ] **Step 5: Commit**

```bash
git add lib/screens/home_shell.dart lib/screens/availability_screen.dart test/availability_share_test.dart
git commit -m "Add availability tab and copy free slots to clipboard"
```
