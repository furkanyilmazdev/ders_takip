import 'package:uuid/uuid.dart';

/// Bir haftalık dersin tek bir tarihteki istisnası: o ders ya iptal edilmiştir
/// ya da başka bir güne/saate alınmıştır. Kuralın kendisi değişmez.
class LessonException {
  /// Kural ve tarihten türetilir; aynı ders için her cihazda aynı kimlik çıkar.
  final String id;
  final String ruleId;

  /// Dersin kurala göre olması gereken gün (saat 00:00).
  final DateTime originalDate;

  /// Dersin alındığı gün ve saat; ikisi de null ise ders iptaldir.
  final DateTime? newDate;
  final int? newStartMinutes;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  LessonException.cancelled({
    required String ruleId,
    required DateTime originalDate,
  }) : this(ruleId: ruleId, originalDate: originalDate);

  LessonException.moved({
    required String ruleId,
    required DateTime originalDate,
    required DateTime newDate,
    required int newStartMinutes,
  }) : this(
         ruleId: ruleId,
         originalDate: originalDate,
         newDate: newDate,
         newStartMinutes: newStartMinutes,
       );

  LessonException({
    required this.ruleId,
    required DateTime originalDate,
    DateTime? newDate,
    this.newStartMinutes,
    DateTime? updatedAt,
    this.deletedAt,
  }) : assert((newDate == null) == (newStartMinutes == null)),
       id = const Uuid().v5(
         Namespace.url.value,
         'ders_takip/$ruleId/${dateKey(originalDate)}',
       ),
       originalDate = _dateOnly(originalDate),
       newDate = newDate == null ? null : _dateOnly(newDate),
       updatedAt = updatedAt ?? DateTime.now().toUtc();

  bool get isCancelled => newDate == null;

  /// Aynı istisna, şimdiki zamanla damgalanmış; [deleted] ise geri alınmış.
  LessonException restamped({required bool deleted}) {
    final now = DateTime.now().toUtc();
    return LessonException(
      ruleId: ruleId,
      originalDate: originalDate,
      newDate: newDate,
      newStartMinutes: newStartMinutes,
      updatedAt: now,
      deletedAt: deleted ? now : null,
    );
  }
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Takvim günü, saat diliminden bağımsız metin olarak: "2026-12-24".
String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';
