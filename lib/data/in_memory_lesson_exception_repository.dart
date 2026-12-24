import '../models/lesson_exception.dart';
import 'lesson_exception_repository.dart';

class InMemoryLessonExceptionRepository implements LessonExceptionRepository {
  final Map<String, LessonException> _byId = {};

  @override
  Future<List<LessonException>> getAll() async {
    return _byId.values.where((e) => e.deletedAt == null).toList();
  }

  @override
  Future<void> save(LessonException exception) async {
    _byId[exception.id] = exception;
  }
}
