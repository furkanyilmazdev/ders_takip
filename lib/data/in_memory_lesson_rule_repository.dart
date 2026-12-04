import '../models/lesson_rule.dart';
import 'lesson_rule_repository.dart';

class InMemoryLessonRuleRepository implements LessonRuleRepository {
  final List<LessonRule> _rules = [];

  @override
  Future<List<LessonRule>> getAll() async {
    return _rules.where((r) => r.deletedAt == null).toList();
  }

  @override
  Future<void> add(LessonRule rule) async {
    _rules.add(rule);
  }

  @override
  Future<void> update(LessonRule rule) async {
    final index = _rules.indexWhere((r) => r.id == rule.id);
    if (index == -1) return;
    _rules[index] = rule;
  }
}
