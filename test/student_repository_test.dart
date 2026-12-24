import 'package:flutter_test/flutter_test.dart';

import 'package:ders_takip/data/in_memory_student_repository.dart';
import 'package:ders_takip/models/student.dart';

void main() {
  test(
    'Silinmiş öğrenci getAll içinde görünmez, geri alınınca döner',
    () async {
      final repo = InMemoryStudentRepository();
      final ayse = Student(name: 'Ayşe');
      await repo.add(ayse);
      await repo.add(Student(name: 'Mert'));

      await repo.update(ayse.copyWith(deletedAt: DateTime.now().toUtc()));
      expect((await repo.getAll()).map((s) => s.name), ['Mert']);

      await repo.update(ayse.copyWith(clearDeletedAt: true));
      expect(
        (await repo.getAll()).map((s) => s.name),
        containsAll(['Ayşe', 'Mert']),
      );
    },
  );
}
