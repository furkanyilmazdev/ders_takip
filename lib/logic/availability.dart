import '../models/availability_slot.dart';
import '../models/lesson_rule.dart';
import '../utils/turkish_format.dart';

/// Tek bir müsaitlik slotunun uzunluğu (dakika).
const int slotLengthMinutes = 30;

/// Izgaranın ilk slotunun başlangıcı: 08:00.
const int gridStartMinutes = 480;

/// Izgaranın bittiği an: 23:00 (son slot 22:30'da başlar).
const int gridEndMinutes = 1380;

/// Izgaradaki tüm slot başlangıçları: 480, 510, …, 1350.
List<int> get gridSlotStarts => [
  for (var m = gridStartMinutes; m < gridEndMinutes; m += slotLengthMinutes) m,
];

/// Slotla kesişen ilk silinmemiş ders (en erken başlayan); yoksa null.
/// Uç uca değme kesişme sayılmaz (bkz. findConflicts).
LessonRule? lessonAt(List<LessonRule> rules, int weekday, int slotStart) {
  final slotEnd = slotStart + slotLengthMinutes;
  LessonRule? best;
  for (final r in rules) {
    if (r.deletedAt != null || r.weekday != weekday) continue;
    final end = r.startMinutes + r.durationMinutes;
    if (r.startMinutes < slotEnd && slotStart < end) {
      if (best == null || r.startMinutes < best.startMinutes) best = r;
    }
  }
  return best;
}

typedef FreeRange = ({int weekday, int startMinutes, int endMinutes});

/// Açık ve dolu olmayan slotları birleştirir; gün, sonra saate göre sıralı.
List<FreeRange> freeRanges(
  List<AvailabilitySlot> slots,
  List<LessonRule> rules,
) {
  final free =
      slots
          .where(
            (s) =>
                s.deletedAt == null &&
                lessonAt(rules, s.weekday, s.startMinutes) == null,
          )
          .map((s) => s.key)
          .toSet()
          .toList()
        ..sort((a, b) {
          final byDay = a.weekday.compareTo(b.weekday);
          return byDay != 0 ? byDay : a.startMinutes.compareTo(b.startMinutes);
        });

  final result = <FreeRange>[];
  for (final k in free) {
    if (result.isNotEmpty) {
      final last = result.last;
      if (last.weekday == k.weekday && last.endMinutes == k.startMinutes) {
        result[result.length - 1] = (
          weekday: last.weekday,
          startMinutes: last.startMinutes,
          endMinutes: k.startMinutes + slotLengthMinutes,
        );
        continue;
      }
    }
    result.add((
      weekday: k.weekday,
      startMinutes: k.startMinutes,
      endMinutes: k.startMinutes + slotLengthMinutes,
    ));
  }
  return result;
}

/// Paylaşılacak metin; aralık yoksa null.
String? formatShareText(List<FreeRange> ranges) {
  if (ranges.isEmpty) return null;
  final sorted = [...ranges]
    ..sort((a, b) {
      final byDay = a.weekday.compareTo(b.weekday);
      return byDay != 0 ? byDay : a.startMinutes.compareTo(b.startMinutes);
    });
  final lines = <String>['Müsait olduğum saatler:'];
  var i = 0;
  while (i < sorted.length) {
    final day = sorted[i].weekday;
    final parts = <String>[];
    while (i < sorted.length && sorted[i].weekday == day) {
      parts.add(
        '${formatMinutes(sorted[i].startMinutes)}–'
        '${formatMinutes(sorted[i].endMinutes)}',
      );
      i++;
    }
    lines.add('${weekdayName(day)}: ${parts.join(', ')}');
  }
  return lines.join('\n');
}
