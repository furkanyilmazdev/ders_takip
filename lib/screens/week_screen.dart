import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../data/sample_data.dart';
import '../logic/week_schedule.dart';
import '../models/lesson_occurrence.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/clipboard.dart';
import '../utils/turkish_format.dart';
import '../widgets/empty_state.dart';
import '../widgets/student_avatar.dart';
import 'add_lesson_sheet.dart';

/// "Ders ekle" akışı. Alt gezinme çubuğundaki düğme de bunu çağırır.
Future<void> showAddLessonFlow(BuildContext context, WidgetRef ref) async {
  final students = ref.read(studentsProvider).value ?? const <Student>[];
  if (students.isEmpty) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Ders eklemek için önce öğrenci ekle')),
      );
    return;
  }

  final draft = await showModalBottomSheet<LessonDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => AddLessonSheet(students: students),
  );
  if (draft == null) return;

  final (studentId, weekday, start, duration) = draft;
  await ref
      .read(lessonRulesProvider.notifier)
      .addRule(
        studentId: studentId,
        weekday: weekday,
        startMinutes: start,
        durationMinutes: duration,
      );
}

class WeekScreen extends ConsumerStatefulWidget {
  const WeekScreen({super.key});

  @override
  ConsumerState<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends ConsumerState<WeekScreen> {
  /// 0: bu hafta, -1: geçen hafta, 1: gelecek hafta...
  int _weekOffset = 0;

  @override
  Widget build(BuildContext context) {
    final studentsAsync = ref.watch(studentsProvider);
    final rulesAsync = ref.watch(lessonRulesProvider);

    if (studentsAsync.hasError || rulesAsync.hasError) {
      return Center(
        child: Text('Hata: ${studentsAsync.error ?? rulesAsync.error}'),
      );
    }
    final students = studentsAsync.value;
    final rules = rulesAsync.value;
    if (students == null || rules == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final now = DateTime.now();
    final studentById = {for (final s in students) s.id: s};
    // Silinmiş öğrencinin dersleri programda görünmez.
    final activeRules = rules
        .where((r) => studentById.containsKey(r.studentId))
        .toList();

    final shownDay = DateTime(now.year, now.month, now.day + 7 * _weekOffset);
    final monday = startOfWeek(shownDay);
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);
    final lessons = buildWeek(shownDay, activeRules);
    final next = findNextLesson(now, activeRules);

    return CustomScrollView(
      // İki sekme aynı anda ağaçta olduğu için ikisi de iOS'un ortak
      // kaydırma denetleyicisine bağlanmasın.
      primary: false,
      slivers: [
        SliverAppBar.large(
          title: Text(switch (_weekOffset) {
            0 => 'Bu Hafta',
            1 => 'Gelecek Hafta',
            -1 => 'Geçen Hafta',
            _ => 'Program',
          }),
          actions: [
            if (_weekOffset != 0)
              TextButton(
                onPressed: () => setState(() => _weekOffset = 0),
                child: const Text('Bugün'),
              ),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          sliver: SliverList.list(
            children: [
              _WeekNavigator(
                label: formatRange(monday, sunday),
                onPrevious: () => setState(() => _weekOffset--),
                onNext: () => setState(() => _weekOffset++),
              ),
              const SizedBox(height: 12),
              _SummaryCard(
                lessons: lessons,
                next: _weekOffset == 0 ? next : null,
                nextStudent: next == null ? null : studentById[next.rule.studentId],
                now: now,
              ),
              const SizedBox(height: 16),
              _DayStrip(monday: monday, lessons: lessons, now: now),
              const SizedBox(height: 8),
              if (students.isEmpty)
                EmptyState(
                  icon: Icons.calendar_month_outlined,
                  title: 'Programın boş',
                  message:
                      'Önce öğrenci ekle, sonra "her Salı 19:00" gibi '
                      'haftalık dersler tanımla. Dersler her hafta '
                      'kendiliğinden oluşur.',
                  action: FilledButton.tonalIcon(
                    onPressed: () => loadSampleData(ref),
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Örnek verilerle doldur'),
                  ),
                )
              else
                for (var i = 0; i < 7; i++)
                  _DaySection(
                    date: DateTime(monday.year, monday.month, monday.day + i),
                    lessons: lessons
                        .where((l) => l.rule.weekday == i + 1)
                        .toList(),
                    studentById: studentById,
                    now: now,
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "‹  30 Kasım – 6 Aralık  ›"
class _WeekNavigator extends StatelessWidget {
  const _WeekNavigator({
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });

  final String label;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Önceki hafta',
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'Sonraki hafta',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

/// Üstteki renkli özet kartı: ders sayısı, toplam saat, sıradaki ders.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.lessons,
    required this.next,
    required this.nextStudent,
    required this.now,
  });

  final List<LessonOccurrence> lessons;
  final LessonOccurrence? next;
  final Student? nextStudent;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final totalMinutes = lessons.fold<int>(
      0,
      (sum, l) => sum + l.rule.durationMinutes,
    );
    final studentCount = lessons.map((l) => l.rule.studentId).toSet().length;
    final onColor = scheme.onPrimary;

    final next = this.next;
    final nextStudent = this.nextStudent;
    final isLive = next != null && !next.start.isAfter(now);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primary, scheme.tertiary],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Stat(value: '${lessons.length}', label: 'ders', color: onColor),
              _Stat(
                value: formatDuration(totalMinutes),
                label: 'toplam',
                color: onColor,
              ),
              _Stat(value: '$studentCount', label: 'öğrenci', color: onColor),
            ],
          ),
          if (next != null && nextStudent != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: onColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    isLive ? Icons.podcasts : Icons.notifications_active_outlined,
                    color: onColor,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isLive ? 'Şu an derste' : 'Sıradaki ders',
                          style: text.labelMedium?.copyWith(
                            color: onColor.withValues(alpha: 0.85),
                          ),
                        ),
                        Text(
                          '${nextStudent.name} · '
                          '${weekdayName(next.start.weekday)} '
                          '${formatTime(next.start)}',
                          style: text.titleSmall?.copyWith(
                            color: onColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    isLive
                        ? 'Bitiş ${formatTime(next.end)}'
                        : formatTimeUntil(now, next.start),
                    style: text.labelLarge?.copyWith(color: onColor),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.color});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: text.headlineSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: text.bodySmall?.copyWith(color: color.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
  }
}

/// Haftanın 7 günü yan yana; bugün vurgulu, her gün için ders noktaları.
class _DayStrip extends StatelessWidget {
  const _DayStrip({
    required this.monday,
    required this.lessons,
    required this.now,
  });

  final DateTime monday;
  final List<LessonOccurrence> lessons;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final date = DateTime(monday.year, monday.month, monday.day + i);
                final isToday = DateUtils.isSameDay(date, now);
                final count = lessons.where((l) => l.rule.weekday == i + 1).length;
                final fg = isToday ? scheme.onPrimary : scheme.onSurface;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isToday ? scheme.primary : scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Text(
                        weekdayShortName(i + 1),
                        style: TextStyle(
                          fontSize: 11,
                          color: fg.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${date.day}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 6,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var d = 0; d < count && d < 3; d++)
                              Container(
                                width: 5,
                                height: 5,
                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                decoration: BoxDecoration(
                                  color: isToday ? scheme.onPrimary : scheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Bir günün başlığı ve o günün ders kartları.
class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.date,
    required this.lessons,
    required this.studentById,
    required this.now,
  });

  final DateTime date;
  final List<LessonOccurrence> lessons;
  final Map<String, Student> studentById;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final isToday = DateUtils.isSameDay(date, now);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                weekdayName(date.weekday),
                style: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isToday ? scheme.primary : null,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatDayMonth(date),
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (isToday) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Bugün',
                    style: text.labelSmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (lessons.isEmpty)
            Text(
              'Ders yok',
              style: text.bodySmall?.copyWith(color: scheme.outline),
            )
          else
            for (final lesson in lessons)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _LessonCard(
                  lesson: lesson,
                  student: studentById[lesson.rule.studentId]!,
                  now: now,
                ),
              ),
        ],
      ),
    );
  }
}

class _LessonCard extends ConsumerWidget {
  const _LessonCard({
    required this.lesson,
    required this.student,
    required this.now,
  });

  final LessonOccurrence lesson;
  final Student student;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final accent = colorForStudentId(student.id);
    final isPast = lesson.end.isBefore(now);
    final isLive = !lesson.start.isAfter(now) && lesson.end.isAfter(now);
    final link = student.meetLink;

    return Opacity(
      opacity: isPast ? 0.55 : 1,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: isLive
              ? BorderSide(color: accent, width: 2)
              : BorderSide.none,
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: accent),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatTime(lesson.start),
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      formatTime(lesson.end),
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      StudentAvatar(student: student, radius: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              student.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              isPast
                                  ? 'Tamamlandı'
                                  : isLive
                                  ? 'Devam ediyor'
                                  : formatDuration(lesson.rule.durationMinutes),
                              style: text.bodySmall?.copyWith(
                                color: isLive ? accent : scheme.onSurfaceVariant,
                                fontWeight: isLive ? FontWeight.w700 : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (link != null)
                IconButton(
                  tooltip: 'Meet linkini kopyala',
                  icon: Icon(Icons.videocam_outlined, color: accent),
                  onPressed: () => copyMeetLink(context, link),
                ),
              PopupMenuButton<String>(
                tooltip: 'Seçenekler',
                onSelected: (value) {
                  if (value == 'delete') _deleteRule(context, ref, lesson.rule);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(Icons.delete_outline),
                      title: Text('Haftalık dersi sil'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _deleteRule(BuildContext context, WidgetRef ref, LessonRule rule) {
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(lessonRulesProvider.notifier);
    notifier.deleteRule(rule);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${student.name} · her ${weekdayName(rule.weekday)} '
            '${formatMinutes(rule.startMinutes)} silindi',
          ),
          action: SnackBarAction(
            label: 'Geri al',
            onPressed: () => notifier.restoreRule(rule),
          ),
        ),
      );
  }
}
