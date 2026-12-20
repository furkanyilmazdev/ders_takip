import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';

import 'availability_screen.dart';
import 'students_screen.dart';
import 'week_screen.dart';

/// Uygulamanın iskeleti: alt gezinme çubuğu ve üç sekme.
/// IndexedStack sayesinde sekme değişince ekranların durumu (ör. hangi
/// haftaya bakıldığı) kaybolmaz.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    // Öğrenci yokken "Ders ekle" düğmesi işe yaramaz ve boş ekran
    // mesajının üstüne biner; o yüzden gizlenir.
    final hasStudents = (ref.watch(studentsProvider).value ?? []).isNotEmpty;
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [WeekScreen(), StudentsScreen(), AvailabilityScreen()],
      ),
      floatingActionButton: _index == 0
          ? (!hasStudents
                ? null
                : FloatingActionButton.extended(
                    heroTag: 'add-lesson',
                    onPressed: () => showAddLessonFlow(context, ref),
                    icon: const Icon(Icons.add),
                    label: const Text('Ders ekle'),
                  ))
          : _index == 1
          ? FloatingActionButton.extended(
              heroTag: 'add-student',
              onPressed: () => showAddStudentFlow(context, ref),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Öğrenci ekle'),
            )
          : FloatingActionButton.extended(
              heroTag: 'share-free',
              onPressed: () => shareFreeSlots(context, ref),
              icon: const Icon(Icons.copy),
              label: const Text('Boş saatleri paylaş'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          setState(() => _index = i);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_view_week_outlined),
            selectedIcon: Icon(Icons.calendar_view_week),
            label: 'Program',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Öğrenciler',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_available_outlined),
            selectedIcon: Icon(Icons.event_available),
            label: 'Müsaitlik',
          ),
        ],
      ),
    );
  }
}
