import '../models/student.dart';

abstract class StudentRepository {
  Future<List<Student>> getAll();
  Future<void> add(Student student);

  /// Aynı id'li kaydı yeni sürümüyle değiştirir (düzenleme, silme, geri alma).
  Future<void> update(Student student);
}
