import 'package:drift/drift.dart';

import '../models/availability_slot.dart';
import 'availability_repository.dart';
import 'database/app_database.dart';

/// Müsaitlik slotlarını cihazdaki SQLite veritabanında tutar.
class DriftAvailabilityRepository implements AvailabilityRepository {
  DriftAvailabilityRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<AvailabilitySlot>> getAll() async {
    final query = _db.select(_db.availabilitySlots)
      ..where((s) => s.deletedAt.isNull())
      ..orderBy([(s) => OrderingTerm(expression: s.rowId)]);
    final rows = await query.get();
    return rows.map(_toModel).toList();
  }

  @override
  Future<void> setOpen(List<SlotKey> keys, bool open) async {
    await _db.transaction(() async {
      for (final key in keys) {
        final existing =
            await (_db.select(_db.availabilitySlots)..where(
                  (s) =>
                      s.weekday.equals(key.weekday) &
                      s.startMinutes.equals(key.startMinutes),
                ))
                .getSingleOrNull();
        final now = DateTime.now().toUtc();
        if (open) {
          if (existing == null) {
            await _db
                .into(_db.availabilitySlots)
                .insert(
                  _toRow(
                    AvailabilitySlot(
                      weekday: key.weekday,
                      startMinutes: key.startMinutes,
                      updatedAt: now,
                    ),
                  ),
                );
          } else if (existing.deletedAt != null) {
            await _restamp(existing.id, now, null);
          }
        } else if (existing != null && existing.deletedAt == null) {
          await _restamp(existing.id, now, now);
        }
      }
    });
  }

  Future<void> _restamp(String id, DateTime now, DateTime? deletedAt) {
    return (_db.update(
      _db.availabilitySlots,
    )..where((s) => s.id.equals(id))).write(
      AvailabilitySlotsCompanion(
        updatedAt: Value(now),
        deletedAt: Value(deletedAt),
      ),
    );
  }

  static AvailabilitySlot _toModel(AvailabilitySlotRow row) => AvailabilitySlot(
    id: row.id,
    weekday: row.weekday,
    startMinutes: row.startMinutes,
    updatedAt: row.updatedAt,
    deletedAt: row.deletedAt,
  );

  static AvailabilitySlotsCompanion _toRow(AvailabilitySlot s) =>
      AvailabilitySlotsCompanion.insert(
        id: s.id,
        weekday: s.weekday,
        startMinutes: s.startMinutes,
        updatedAt: s.updatedAt,
        deletedAt: Value(s.deletedAt),
      );
}
