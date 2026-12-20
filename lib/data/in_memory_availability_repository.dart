import '../models/availability_slot.dart';
import 'availability_repository.dart';

class InMemoryAvailabilityRepository implements AvailabilityRepository {
  final List<AvailabilitySlot> _slots = [];

  @override
  Future<List<AvailabilitySlot>> getAll() async {
    return _slots.where((s) => s.deletedAt == null).toList();
  }

  @override
  Future<void> setOpen(List<SlotKey> keys, bool open) async {
    for (final key in keys) {
      final index = _slots.indexWhere((s) => s.key == key);
      if (open) {
        if (index == -1) {
          _slots.add(
            AvailabilitySlot(
              weekday: key.weekday,
              startMinutes: key.startMinutes,
            ),
          );
        } else if (_slots[index].deletedAt != null) {
          _slots[index] = _slots[index].copyWith(clearDeletedAt: true);
        }
      } else if (index != -1 && _slots[index].deletedAt == null) {
        _slots[index] = _slots[index].copyWith(
          deletedAt: DateTime.now().toUtc(),
        );
      }
    }
  }
}
