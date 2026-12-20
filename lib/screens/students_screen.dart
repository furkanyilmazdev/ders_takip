import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../data/sample_data.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/clipboard.dart';
import '../utils/turkish_format.dart';
import '../widgets/empty_state.dart';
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
        SliverAppBar.large(
          title: const Text('Öğrenciler'),
          actions: [
            if ((students.value ?? []).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Chip(
                  avatar: const Icon(Icons.people_alt_outlined, size: 18),
                  label: Text('${students.value!.length}'),
                ),
              ),
          ],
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
                    action: FilledButton.tonalIcon(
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
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                sliver: SliverList.separated(
                  itemCount: list.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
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
          borderRadius: BorderRadius.circular(18),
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
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 6,
          ),
          leading: StudentAvatar(student: student, radius: 22),
          title: Text(
            student.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _InfoBit(
                  icon: Icons.event_repeat,
                  text: rules.isEmpty
                      ? 'Ders yok'
                      : 'Haftada ${rules.length} ders',
                ),
                _InfoBit(
                  icon: link == null
                      ? Icons.videocam_off_outlined
                      : Icons.videocam_outlined,
                  text: link == null ? 'Link yok' : 'Meet hazır',
                ),
              ],
            ),
          ),
          trailing: link == null
              ? const Icon(Icons.chevron_right)
              : IconButton.filledTonal(
                  tooltip: 'Meet linkini kopyala',
                  icon: const Icon(Icons.video_call_outlined),
                  onPressed: () => copyMeetLink(context, link),
                ),
          onTap: () => _showStudentDetail(context, student, rules),
        ),
      ),
    );
  }
}

class _InfoBit extends StatelessWidget {
  const _InfoBit({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12.5, color: color)),
      ],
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
    useSafeArea: true,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      final scheme = Theme.of(context).colorScheme;
      final link = student.meetLink;
      return Padding(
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
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            Text('Haftalık dersler', style: text.titleSmall),
            const SizedBox(height: 8),
            if (sorted.isEmpty)
              Text(
                'Bu öğrenci için henüz ders kuralı yok. '
                '"Bu Hafta" sekmesinden ekleyebilirsin.',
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
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.event_repeat, size: 18, color: color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Her ${weekdayName(r.weekday)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${formatMinutes(r.startMinutes)} · '
                        '${formatDuration(r.durationMinutes)}',
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (link != null)
              FilledButton.icon(
                onPressed: () => copyMeetLink(context, link),
                icon: const Icon(Icons.copy),
                label: const Text('Meet linkini kopyala'),
              )
            else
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
