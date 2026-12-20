import '../models/availability_slot.dart';

abstract class AvailabilityRepository {
  /// Yalnızca silinmemiş (açık) slotları döner.
  Future<List<AvailabilitySlot>> getAll();

  /// Verilen slotları açar ya da kapatır.
  Future<void> setOpen(List<SlotKey> keys, bool open);
}
