import '../models/lesson_occurrence.dart';
import '../models/lesson_rule.dart';

/// Verilen günün içinde bulunduğu haftanın pazartesisi (saat 00:00).
DateTime startOfWeek(DateTime day) {
  return DateTime(
    day.year,
    day.month,
    day.day - (day.weekday - DateTime.monday),
  );
}

/// Kurallardan bir haftanın derslerini üretir, saate göre sıralar.
///
/// Tarih, bileşenlerinden (yıl, ay, gün, saat, dakika) kurulur; üzerine
/// Duration eklenmez. Böylece yaz saati geçişlerinden etkilenmez.
/// DateTime, taşan gün ve dakikaları kendisi düzeltir (ör. 32 Aralık -> 1 Ocak).
List<LessonOccurrence> buildWeek(
  DateTime anyDayInWeek,
  List<LessonRule> rules,
) {
  final monday = startOfWeek(anyDayInWeek);
  final result = <LessonOccurrence>[];

  for (final rule in rules) {
    if (rule.deletedAt != null) continue;
    final day = monday.day + (rule.weekday - DateTime.monday);
    final start = DateTime(
      monday.year,
      monday.month,
      day,
      0,
      rule.startMinutes,
    );
    final end = DateTime(
      monday.year,
      monday.month,
      day,
      0,
      rule.startMinutes + rule.durationMinutes,
    );
    result.add(LessonOccurrence(rule: rule, start: start, end: end));
  }

  result.sort((a, b) => a.start.compareTo(b.start));
  return result;
}

/// Şu an devam eden ya da sıradaki ilk ders (bu hafta ve gelecek hafta içinde).
LessonOccurrence? findNextLesson(DateTime now, List<LessonRule> rules) {
  final candidates = [
    ...buildWeek(now, rules),
    ...buildWeek(DateTime(now.year, now.month, now.day + 7), rules),
  ];
  for (final o in candidates) {
    if (o.end.isAfter(now)) return o;
  }
  return null;
}

/// Yeni bir dersin, aynı gün mevcut derslerden biriyle saat olarak
/// çakışıp çakışmadığını bulur. Biri bitince diğeri başlıyorsa
/// (ör. 19:00–20:00 ve 20:00–21:00) bu çakışma sayılmaz.
List<LessonRule> findConflicts(
  List<LessonRule> rules, {
  required int weekday,
  required int startMinutes,
  required int durationMinutes,
}) {
  final end = startMinutes + durationMinutes;
  return rules.where((r) {
    if (r.deletedAt != null || r.weekday != weekday) return false;
    final rEnd = r.startMinutes + r.durationMinutes;
    return startMinutes < rEnd && r.startMinutes < end;
  }).toList()..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
}
