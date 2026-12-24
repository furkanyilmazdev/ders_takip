import 'package:drift/drift.dart';

import '../models/lesson_rule.dart';
import 'database/app_database.dart';
import 'lesson_rule_repository.dart';

/// Ders kurallarını cihazdaki SQLite veritabanında tutar.
class DriftLessonRuleRepository implements LessonRuleRepository {
  DriftLessonRuleRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<LessonRule>> getAll() async {
    final query = _db.select(_db.lessonRules)
      ..where((r) => r.deletedAt.isNull())
      ..orderBy([(r) => OrderingTerm(expression: r.rowId)]);
    final rows = await query.get();
    return rows.map(_toModel).toList();
  }

  @override
  Future<void> add(LessonRule rule) async {
    await _db.into(_db.lessonRules).insert(_toRow(rule));
  }

  @override
  Future<void> update(LessonRule rule) async {
    await _db.update(_db.lessonRules).replace(_toRow(rule));
  }

  static LessonRule _toModel(LessonRuleRow row) => LessonRule(
    id: row.id,
    studentId: row.studentId,
    weekday: row.weekday,
    startMinutes: row.startMinutes,
    durationMinutes: row.durationMinutes,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
  );

  static LessonRulesCompanion _toRow(LessonRule r) =>
      LessonRulesCompanion.insert(
        id: r.id,
        studentId: r.studentId,
        weekday: r.weekday,
        startMinutes: r.startMinutes,
        durationMinutes: r.durationMinutes,
        updatedAt: r.updatedAt,
        deletedAt: Value(r.deletedAt),
      );
}
