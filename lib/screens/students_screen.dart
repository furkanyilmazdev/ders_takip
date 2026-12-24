import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../data/sample_data.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/meet_link.dart';
import '../utils/turkish_format.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_title.dart';
import '../widgets/student_avatar.dart';
import 'add_student_dialog.dart';

/// "Öğrenci ekle" akışı. Alt gezinme çubuğundaki düğme de bunu çağırır.
Future<void> showAddStudentFlow(BuildContext context, WidgetRef ref) async {
  final result = await showDialog<(String, String?)>(
    context: context,
    builder: (context) => const AddStudentDialog(),
  );
  if (result == null) return;
  final (name, link) = result;
  await ref.read(studentsProvider.notifier).addStudent(name, meetLink: link);
}

/// Kayıtlı öğrencilerin haftalık ders sayısı (silinmişlerinki sayılmaz).
int _activeCount(List<Student> students, List<LessonRule> rules) {
  final ids = {for (final s in students) s.id};
  return rules.where((r) => ids.contains(r.studentId)).length;
}

class StudentsScreen extends ConsumerWidget {
  const StudentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final students = ref.watch(studentsProvider);
    final rules = ref.watch(lessonRulesProvider).value ?? const <LessonRule>[];

    return CustomScrollView(
      // İki sekme aynı anda ağaçta olduğu için ikisi de iOS'un ortak
      // kaydırma denetleyicisine bağlanmasın.
      primary: false,
      slivers: [
        SliverAppBar(
          pinned: true,
          toolbarHeight: AppTheme.toolbarHeight,
          title: PageTitle(
            title: 'Öğrenciler',
            subtitle: switch (students.value?.length ?? 0) {
              0 => 'Ders verdiğin kişiler',
              final n =>
                '$n öğrenci · haftada ${_activeCount(students.value!, rules)} ders',
            },
          ),
        ),
        ...students.when<List<Widget>>(
          loading: () => [
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (error, stack) => [
            SliverFillRemaining(child: Center(child: Text('Hata: $error'))),
          ],
          data: (list) {
            if (list.isEmpty) {
              return [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.school_outlined,
                    title: 'Henüz öğrenci yok',
                    message:
                        'Sağ alttaki düğmeyle ilk öğrencini ekle ya da '
                        'uygulamayı örnek verilerle dene.',
                    action: FilledButton.icon(
                      onPressed: () => loadSampleData(ref),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Örnek verilerle doldur'),
                    ),
                  ),
                ),
              ];
            }
            return [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                sliver: SliverList.separated(
                  itemCount: list.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final student = list[index];
                    final studentRules = rules
                        .where((r) => r.studentId == student.id)
                        .toList();
                    return _StudentTile(student: student, rules: studentRules);
                  },
                ),
              ),
            ];
          },
        ),
      ],
    );
  }
}

class _StudentTile extends ConsumerWidget {
  const _StudentTile({required this.student, required this.rules});

  final Student student;
  final List<LessonRule> rules;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final link = student.meetLink;

    return Dismissible(
      key: ValueKey(student.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
      ),
      onDismissed: (_) {
        final messenger = ScaffoldMessenger.of(context);
        final notifier = ref.read(studentsProvider.notifier);
        notifier.deleteStudent(student);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text('${student.name} silindi'),
            action: SnackBarAction(
              label: 'Geri al',
              onPressed: () => notifier.restoreStudent(student),
            ),
          ),
        );
      },
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showStudentDetail(context, student, rules),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                StudentAvatar(student: student, radius: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        student.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      _WeekDots(
                        days: {for (final r in rules) r.weekday},
                        color: colorForStudentId(student.id),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (link == null)
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant)
                else
                  IconButton(
                    tooltip: 'Meet dersini aç',
                    icon: const Icon(Icons.videocam_outlined),
                    onPressed: () => openMeetLink(context, link),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Haftanın 7 günü küçük kutular halinde; ders olan günler boyalı.
class _WeekDots extends StatelessWidget {
  const _WeekDots({required this.days, required this.color});

  final Set<int> days;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sorted = days.toList()..sort();
    return Semantics(
      label: days.isEmpty
          ? 'Ders yok'
          : 'Ders günleri: ${sorted.map(weekdayName).join(', ')}',
      excludeSemantics: true,
      // Dar ekranda alt satıra taşmasın, küçülsün.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          spacing: 4,
          children: [
            for (var day = 1; day <= 7; day++)
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: days.contains(day) ? color : scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  weekdayShortName(day)[0],
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: days.contains(day)
                        ? AppTheme.ink
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Öğrenciye dokununca açılan alt sayfa: ders saatleri ve Meet linki.
void _showStudentDetail(
  BuildContext context,
  Student student,
  List<LessonRule> rules,
) {
  final sorted = [...rules]
    ..sort((a, b) {
      final byDay = a.weekday.compareTo(b.weekday);
      return byDay != 0 ? byDay : a.startMinutes.compareTo(b.startMinutes);
    });
  final color = colorForStudentId(student.id);

  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    // Küçük ekranda içerik sığmazsa sayfa büyüsün ve kaysın.
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      final link = student.meetLink;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: StudentAvatar(student: student, radius: 36)),
            const SizedBox(height: 12),
            Text(
              student.name,
              textAlign: TextAlign.center,
              style: text.headlineSmall,
            ),
            const SizedBox(height: 20),
            Text('Haftalık dersler', style: text.titleMedium),
            const SizedBox(height: 8),
            if (sorted.isEmpty)
              Text(
                'Bu öğrenci için henüz ders kuralı yok. '
                '"Program" sekmesinden ekleyebilirsin.',
                style: text.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            for (final r in sorted)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.event_repeat,
                        size: 18,
                        color: AppTheme.ink,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Her ${weekdayName(r.weekday)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink,
                          ),
                        ),
                      ),
                      Text(
                        '${formatMinutes(r.startMinutes)} · '
                        '${formatDuration(r.durationMinutes)}',
                        style: const TextStyle(color: AppTheme.ink),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (link != null) ...[
              FilledButton.icon(
                onPressed: () => openMeetLink(context, link),
                icon: const Icon(Icons.videocam_outlined),
                label: const Text('Meet dersini aç'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => copyMeetLink(context, link),
                icon: const Icon(Icons.copy),
                label: const Text('Meet linkini kopyala'),
              ),
            ] else
              Text(
                'Meet linki eklenmemiş.',
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      );
    },
  );
}
