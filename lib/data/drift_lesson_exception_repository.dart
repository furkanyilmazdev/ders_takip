import 'package:drift/drift.dart';

import '../models/lesson_exception.dart';
import 'database/app_database.dart';
import 'lesson_exception_repository.dart';

/// Tek seferlik erteleme ve iptalleri cihazdaki SQLite veritabanında tutar.
class DriftLessonExceptionRepository implements LessonExceptionRepository {
  DriftLessonExceptionRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<LessonException>> getAll() async {
    final query = _db.select(_db.lessonExceptions)
      ..where((e) => e.deletedAt.isNull());
    return (await query.get()).map(_toModel).toList();
  }

  @override
  Future<void> save(LessonException e) async {
    final newDate = e.newDate;
    await _db
        .into(_db.lessonExceptions)
        .insertOnConflictUpdate(
          LessonExceptionsCompanion.insert(
            id: e.id,
            ruleId: e.ruleId,
            originalDate: dateKey(e.originalDate),
            // Value(null) bilerek yazılır: taşınmış ders iptal edilince
            // eski yeni-saat bilgisi satırda kalmasın.
            newDate: Value(newDate == null ? null : dateKey(newDate)),
            newStartMinutes: Value(e.newStartMinutes),
            updatedAt: e.updatedAt,
            deletedAt: Value(e.deletedAt),
          ),
        );
  }

  static LessonException _toModel(LessonExceptionRow row) => LessonException(
    ruleId: row.ruleId,
    originalDate: DateTime.parse(row.originalDate),
    newDate: row.newDate == null ? null : DateTime.parse(row.newDate!),
    newStartMinutes: row.newStartMinutes,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
  );
}
