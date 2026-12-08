import 'package:drift/drift.dart';

import '../models/student.dart';
import 'database/app_database.dart';
import 'student_repository.dart';

/// Öğrencileri cihazdaki SQLite veritabanında tutar.
/// Uygulama kapanıp açılınca veri kaybolmaz.
class DriftStudentRepository implements StudentRepository {
  DriftStudentRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<Student>> getAll() async {
    final query = _db.select(_db.students)
      ..where((s) => s.deletedAt.isNull())
      // Eklenme sırası (bellek içi sürümle aynı davranış).
      ..orderBy([(s) => OrderingTerm(expression: s.rowId)]);
    final rows = await query.get();
    return rows.map(_toModel).toList();
  }

  @override
  Future<void> add(Student student) async {
    await _db.into(_db.students).insert(_toRow(student));
  }

  @override
  Future<void> update(Student student) async {
    // Kayıt yoksa hiçbir şey yapmaz (bellek içi sürümle aynı).
    await _db.update(_db.students).replace(_toRow(student));
  }

  static Student _toModel(StudentRow row) => Student(
    id: row.id,
    name: row.name,
    meetLink: row.meetLink,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
  );

  static StudentsCompanion _toRow(Student s) => StudentsCompanion.insert(
    id: s.id,
    name: s.name,
    meetLink: Value(s.meetLink),
    updatedAt: s.updatedAt,
    deletedAt: Value(s.deletedAt),
  );
}
