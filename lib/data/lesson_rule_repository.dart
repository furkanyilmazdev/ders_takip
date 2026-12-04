import '../models/lesson_rule.dart';

abstract class LessonRuleRepository {
  Future<List<LessonRule>> getAll();
  Future<void> add(LessonRule rule);
  Future<void> update(LessonRule rule);
}
