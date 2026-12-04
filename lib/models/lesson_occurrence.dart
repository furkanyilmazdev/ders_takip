import 'lesson_rule.dart';

/// Bir kuralın belirli bir haftadaki somut dersi.
/// Veritabanına yazılmaz; kurallardan her seferinde yeniden üretilir.
class LessonOccurrence {
  final LessonRule rule;
  final DateTime start;
  final DateTime end;

  const LessonOccurrence({
    required this.rule,
    required this.start,
    required this.end,
  });
}
