import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';

/// Sunum ve deneme için uydurma örnek veri. Gerçek kişi bilgisi içermez.
/// Boş uygulamayı deneme ve sunum için tek dokunuşla doldurur.
Future<void> loadSampleData(WidgetRef ref) async {
  final students = ref.read(studentsProvider.notifier);
  final rules = ref.read(lessonRulesProvider.notifier);
  final today = DateTime.now().weekday;

  int dayAfter(int offset) => (today - 1 + offset) % 7 + 1;

  final samples = [
    (
      'Ayşe Demir',
      'https://meet.google.com/abc-defg-hij',
      dayAfter(0),
      19 * 60,
      60,
    ),
    (
      'Mert Kaya',
      'https://meet.google.com/klm-nopq-rst',
      dayAfter(1),
      17 * 60 + 30,
      90,
    ),
    ('Zeynep Arslan', null, dayAfter(2), 18 * 60, 60),
    (
      'Can Öztürk',
      'https://meet.google.com/uvw-xyza-bcd',
      dayAfter(4),
      11 * 60,
      45,
    ),
    (
      'Elif Şahin',
      'https://meet.google.com/efg-hijk-lmn',
      dayAfter(5),
      14 * 60,
      60,
    ),
  ];

  String? firstStudentId;
  for (final (name, link, weekday, start, duration) in samples) {
    final student = await students.addStudent(name, meetLink: link);
    firstStudentId ??= student.id;
    await rules.addRule(
      studentId: student.id,
      weekday: weekday,
      startMinutes: start,
      durationMinutes: duration,
    );
  }

  // Ayşe'ye haftada ikinci bir ders.
  await rules.addRule(
    studentId: firstStudentId!,
    weekday: dayAfter(3),
    startMinutes: 20 * 60,
    durationMinutes: 60,
  );
}
