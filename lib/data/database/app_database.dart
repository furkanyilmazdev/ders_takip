import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Öğrenciler tablosu. Modeldeki `Student` sınıfıyla karışmasın diye
/// Drift'in ürettiği satır sınıfının adı `StudentRow`.
@DataClassName('StudentRow')
class Students extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get meetLink => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Haftalık ders kuralları ("her Salı 19:00").
@DataClassName('LessonRuleRow')
class LessonRules extends Table {
  TextColumn get id => text()();
  TextColumn get studentId => text().references(Students, #id)();
  IntColumn get weekday => integer()();
  IntColumn get startMinutes => integer()();
  IntColumn get durationMinutes => integer()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Öğretmenin haftalık müsaitlik slotları (yarım saatlik dilimler).
/// Kapatılan slot silinmez, `deletedAt` ile işaretlenir; aynı (gün, saat)
/// yeniden açılınca aynı satır geri getirilir.
@DataClassName('AvailabilitySlotRow')
class AvailabilitySlots extends Table {
  TextColumn get id => text()();
  IntColumn get weekday => integer()();
  IntColumn get startMinutes => integer()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {weekday, startMinutes},
  ];
}

/// Haftalık bir dersin tek bir tarihteki iptali ya da ertelemesi.
/// Günler, saat diliminden etkilenmesin diye "2026-12-24" biçiminde metindir.
/// `newDate` ve `newStartMinutes` boşsa ders iptal edilmiştir.
@DataClassName('LessonExceptionRow')
class LessonExceptions extends Table {
  TextColumn get id => text()();
  TextColumn get ruleId => text().references(LessonRules, #id)();
  TextColumn get originalDate => text()();
  TextColumn get newDate => text().nullable()();
  IntColumn get newStartMinutes => integer().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(
  tables: [Students, LessonRules, AvailabilitySlots, LessonExceptions],
)
class AppDatabase extends _$AppDatabase {
  /// Uygulamada: telefonun belgeler klasöründeki `ders_takip.sqlite` dosyası.
  AppDatabase() : super(driftDatabase(name: 'ders_takip'));

  /// Testlerde: bellek içi veritabanı gibi özel bir bağlantı verilebilir.
  AppDatabase.forTesting(super.executor);

  /// Tablo yapısı her değiştiğinde artırılır ve [migration] içine
  /// geçiş adımı yazılır; yoksa eski kullanıcıların verisi bozulur.
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(availabilitySlots);
      if (from < 3) await m.createTable(lessonExceptions);
    },
    beforeOpen: (details) async {
      // SQLite yabancı anahtar kontrolünü varsayılan olarak kapalı tutar.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
