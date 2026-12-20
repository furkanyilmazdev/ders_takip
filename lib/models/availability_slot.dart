import 'package:uuid/uuid.dart';

/// Bir slotun haftadaki yeri: gün + günün kaçıncı dakikasında başladığı.
typedef SlotKey = ({int weekday, int startMinutes});

/// Öğretmenin haftalık "müsaitim" dediği tek bir yarım saatlik dilim.
class AvailabilitySlot {
  final String id;
  final int weekday;
  final int startMinutes;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  AvailabilitySlot({
    String? id,
    required this.weekday,
    required this.startMinutes,
    DateTime? updatedAt,
    this.deletedAt,
  }) : id = id ?? const Uuid().v4(),
       updatedAt = updatedAt ?? DateTime.now().toUtc();

  SlotKey get key => (weekday: weekday, startMinutes: startMinutes);

  AvailabilitySlot copyWith({
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return AvailabilitySlot(
      id: id,
      weekday: weekday,
      startMinutes: startMinutes,
      updatedAt: DateTime.now().toUtc(),
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }
}
