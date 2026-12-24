import '../models/lesson_exception.dart';

/// Tek seferlik erteleme ve iptallerin depo sözleşmesi.
abstract class LessonExceptionRepository {
  /// Geri alınmamış (deletedAt boş) istisnalar.
  Future<List<LessonException>> getAll();

  /// Ekler; aynı dersin istisnası zaten varsa üzerine yazar.
  Future<void> save(LessonException exception);
}
