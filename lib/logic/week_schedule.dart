import '../models/lesson_exception.dart';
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

/// Bir günün [minutes]. dakikası.
///
/// Tarih, bileşenlerinden (yıl, ay, gün, saat, dakika) kurulur; üzerine
/// Duration eklenmez. Böylece yaz saati geçişlerinden etkilenmez.
/// DateTime, taşan gün ve dakikaları kendisi düzeltir (ör. 32 Aralık -> 1 Ocak).
DateTime _at(DateTime day, int minutes) =>
    DateTime(day.year, day.month, day.day, 0, minutes);

/// Kurallardan bir haftanın derslerini üretir, saate göre sıralar.
///
/// İptal edilen ders kendi gününde, `isCancelled` işaretiyle listede kalır.
/// Taşınan ders yalnızca yeni gününün haftasında yer alır.
List<LessonOccurrence> buildWeek(
  DateTime anyDayInWeek,
  List<LessonRule> rules, [
  List<LessonException> exceptions = const [],
]) {
  final monday = startOfWeek(anyDayInWeek);
  final result = <LessonOccurrence>[];
  final ruleById = {
    for (final r in rules)
      if (r.deletedAt == null) r.id: r,
  };
  final active = exceptions.where((e) => e.deletedAt == null).toList();
  final exceptionByDay = {
    for (final e in active) (e.ruleId, dateKey(e.originalDate)): e,
  };

  for (final rule in ruleById.values) {
    final day = DateTime(
      monday.year,
      monday.month,
      monday.day + (rule.weekday - DateTime.monday),
    );
    final exception = exceptionByDay[(rule.id, dateKey(day))];
    // Taşınan dersler aşağıda, yeni günlerine göre eklenir.
    if (exception != null && !exception.isCancelled) continue;
    final start = _at(day, rule.startMinutes);
    result.add(
      LessonOccurrence(
        rule: rule,
        start: start,
        end: _at(day, rule.startMinutes + rule.durationMinutes),
        originalStart: start,
        exception: exception,
      ),
    );
  }

  for (final e in active) {
    final rule = ruleById[e.ruleId];
    final newDate = e.newDate;
    if (rule == null || newDate == null) continue;
    if (startOfWeek(newDate) != monday) continue;
    result.add(
      LessonOccurrence(
        rule: rule,
        start: _at(newDate, e.newStartMinutes!),
        end: _at(newDate, e.newStartMinutes! + rule.durationMinutes),
        originalStart: _at(e.originalDate, rule.startMinutes),
        exception: e,
      ),
    );
  }

  result.sort((a, b) => a.start.compareTo(b.start));
  return result;
}

/// Şu an devam eden ya da sıradaki ilk ders; iptal edilenler atlanır.
/// Art arda iptaller olabileceği için birkaç hafta ileriye bakılır.
LessonOccurrence? findNextLesson(
  DateTime now,
  List<LessonRule> rules, [
  List<LessonException> exceptions = const [],
]) {
  for (var week = 0; week < 8; week++) {
    final day = DateTime(now.year, now.month, now.day + 7 * week);
    for (final o in buildWeek(day, rules, exceptions)) {
      if (!o.isCancelled && o.end.isAfter(now)) return o;
    }
  }
  return null;
}

/// [lesson] verilen gün ve saate alınırsa çakışacağı dersler. Dersin kendisi
/// ve iptal edilenler sayılmaz; uç uca değme çakışma değildir.
List<LessonOccurrence> findMoveConflicts(
  LessonOccurrence lesson,
  List<LessonRule> rules,
  List<LessonException> exceptions, {
  required DateTime newDate,
  required int newStartMinutes,
}) {
  final start = _at(newDate, newStartMinutes);
  final end = _at(newDate, newStartMinutes + lesson.rule.durationMinutes);
  return buildWeek(newDate, rules, exceptions).where((o) {
    final isSelf =
        o.rule.id == lesson.rule.id && o.originalStart == lesson.originalStart;
    return !isSelf &&
        !o.isCancelled &&
        start.isBefore(o.end) &&
        o.start.isBefore(end);
  }).toList();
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
