import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/availability_slot.dart';
import '../models/lesson_exception.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import 'availability_repository.dart';
import 'database/app_database.dart';
import 'drift_availability_repository.dart';
import 'drift_lesson_exception_repository.dart';
import 'drift_lesson_rule_repository.dart';
import 'drift_student_repository.dart';
import 'lesson_exception_repository.dart';
import 'lesson_rule_repository.dart';
import 'student_repository.dart';

// --- Veritabanı. Uygulama boyunca tek bağlantı açılır.
// Testlerde `databaseProvider.overrideWithValue(...)` ile bellek içi
// veritabanı verilir.

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

// --- Depolar (repository). Ekranlar yalnızca sözleşmeyi (soyut sınıfı) bilir;
// veri bellekte mi, SQLite'ta mı, sunucuda mı, burası dışında kimse bilmez.

final studentRepositoryProvider = Provider<StudentRepository>((ref) {
  return DriftStudentRepository(ref.watch(databaseProvider));
});

final lessonRuleRepositoryProvider = Provider<LessonRuleRepository>((ref) {
  return DriftLessonRuleRepository(ref.watch(databaseProvider));
});

final lessonExceptionRepositoryProvider = Provider<LessonExceptionRepository>((
  ref,
) {
  return DriftLessonExceptionRepository(ref.watch(databaseProvider));
});

final availabilityRepositoryProvider = Provider<AvailabilityRepository>((ref) {
  return DriftAvailabilityRepository(ref.watch(databaseProvider));
});

// --- Öğrenciler

class StudentsNotifier extends AsyncNotifier<List<Student>> {
  @override
  Future<List<Student>> build() {
    return ref.watch(studentRepositoryProvider).getAll();
  }

  Future<Student> addStudent(String name, {String? meetLink}) async {
    final repo = ref.read(studentRepositoryProvider);
    final student = Student(name: name, meetLink: meetLink);
    await repo.add(student);
    state = AsyncData(await repo.getAll());
    return student;
  }

  /// Yumuşak silme: kayıt silinmez, deletedAt ile işaretlenir.
  Future<void> deleteStudent(Student student) async {
    // Önce ekrandan hemen kaldır (kaydırarak silme animasyonu için gerekli).
    final current = state.value ?? [];
    state = AsyncData(current.where((s) => s.id != student.id).toList());

    final repo = ref.read(studentRepositoryProvider);
    await repo.update(student.copyWith(deletedAt: DateTime.now().toUtc()));
    state = AsyncData(await repo.getAll());
  }

  Future<void> restoreStudent(Student student) async {
    final repo = ref.read(studentRepositoryProvider);
    await repo.update(student.copyWith(clearDeletedAt: true));
    state = AsyncData(await repo.getAll());
  }
}

final studentsProvider = AsyncNotifierProvider<StudentsNotifier, List<Student>>(
  StudentsNotifier.new,
);

// --- Ders kuralları ("her Salı 19:00")

class LessonRulesNotifier extends AsyncNotifier<List<LessonRule>> {
  @override
  Future<List<LessonRule>> build() {
    return ref.watch(lessonRuleRepositoryProvider).getAll();
  }

  Future<void> addRule({
    required String studentId,
    required int weekday,
    required int startMinutes,
    required int durationMinutes,
  }) async {
    final repo = ref.read(lessonRuleRepositoryProvider);
    await repo.add(
      LessonRule(
        studentId: studentId,
        weekday: weekday,
        startMinutes: startMinutes,
        durationMinutes: durationMinutes,
      ),
    );
    state = AsyncData(await repo.getAll());
  }

  Future<void> deleteRule(LessonRule rule) async {
    final repo = ref.read(lessonRuleRepositoryProvider);
    await repo.update(rule.copyWith(deletedAt: DateTime.now().toUtc()));
    state = AsyncData(await repo.getAll());
  }

  Future<void> restoreRule(LessonRule rule) async {
    final repo = ref.read(lessonRuleRepositoryProvider);
    await repo.update(rule.copyWith(clearDeletedAt: true));
    state = AsyncData(await repo.getAll());
  }
}

final lessonRulesProvider =
    AsyncNotifierProvider<LessonRulesNotifier, List<LessonRule>>(
      LessonRulesNotifier.new,
    );

// --- Ders istisnaları (tek seferlik erteleme ve iptal)

class LessonExceptionsNotifier extends AsyncNotifier<List<LessonException>> {
  @override
  Future<List<LessonException>> build() {
    return ref.watch(lessonExceptionRepositoryProvider).getAll();
  }

  Future<void> save(LessonException exception) async {
    final repo = ref.read(lessonExceptionRepositoryProvider);
    await repo.save(exception);
    state = AsyncData(await repo.getAll());
  }

  /// İstisnayı geri alır; ders kuraldaki gün ve saatine döner.
  Future<void> remove(LessonException exception) =>
      save(exception.restamped(deleted: true));
}

final lessonExceptionsProvider =
    AsyncNotifierProvider<LessonExceptionsNotifier, List<LessonException>>(
      LessonExceptionsNotifier.new,
    );

// --- Müsaitlik (haftalık açık slotlar)

class AvailabilityNotifier extends AsyncNotifier<List<AvailabilitySlot>> {
  @override
  Future<List<AvailabilitySlot>> build() {
    return ref.watch(availabilityRepositoryProvider).getAll();
  }

  /// Verilen slotları açar ya da kapatır, sonra durumu yeniden yükler.
  Future<void> setOpen(List<SlotKey> keys, bool open) async {
    final repo = ref.read(availabilityRepositoryProvider);
    await repo.setOpen(keys, open);
    state = AsyncData(await repo.getAll());
  }
}

final availabilityProvider =
    AsyncNotifierProvider<AvailabilityNotifier, List<AvailabilitySlot>>(
      AvailabilityNotifier.new,
    );
