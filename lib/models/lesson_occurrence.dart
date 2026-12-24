import 'lesson_exception.dart';
import 'lesson_rule.dart';

/// Bir kuralın belirli bir haftadaki somut dersi.
/// Veritabanına yazılmaz; kural ve istisnalardan her seferinde üretilir.
class LessonOccurrence {
  final LessonRule rule;
  final DateTime start;
  final DateTime end;

  /// Kurala göre olması gereken başlangıç; ders taşınmadıysa [start] ile aynı.
  final DateTime originalStart;

  /// Bu derse uygulanan istisna; normal derste null.
  final LessonException? exception;

  const LessonOccurrence({
    required this.rule,
    required this.start,
    required this.end,
    required this.originalStart,
    this.exception,
  });

  bool get isCancelled => exception?.isCancelled ?? false;
  bool get isMoved => exception != null && !isCancelled;

  /// Dersin gün içindeki başlangıç dakikası (taşındıysa yeni saati).
  int get startMinutes => start.hour * 60 + start.minute;
}
