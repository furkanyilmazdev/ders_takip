import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    builder: (context) => AddLessonSheet(
      students: students,
      // Yalnızca hâlâ kayıtlı öğrencilerin dersleri çakışma sayılır.
      existingRules: (ref.read(lessonRulesProvider).value ?? const [])
          .where((r) => students.any((s) => s.id == r.studentId))
          .toList(),
    ),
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

  /// Gün şeridine dokununca ilgili güne kaydırmak için her günün anahtarı.
  final _dayKeys = List.generate(7, (_) => GlobalKey());

  void _scrollToDay(int index) {
    final context = _dayKeys[index].currentContext;
    if (context == null) return;
    HapticFeedback.selectionClick();
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
    );
  }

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
          // 7 gün az olduğundan hepsi tek sütunda kurulur; böylece gün
          // şeridinden henüz ekranda olmayan bir güne de kaydırılabilir.
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Greeting(now: now),
                const SizedBox(height: 16),
                _WeekNavigator(
                  label: formatRange(monday, sunday),
                  onPrevious: () => setState(() => _weekOffset--),
                  onNext: () => setState(() => _weekOffset++),
                ),
                const SizedBox(height: 12),
                _SummaryCard(
                  lessons: lessons,
                  next: _weekOffset == 0 ? next : null,
                  nextStudent: next == null
                      ? null
                      : studentById[next.rule.studentId],
                  now: now,
                ),
                const SizedBox(height: 16),
                _DayStrip(
                  monday: monday,
                  lessons: lessons,
                  now: now,
                  onDayTap: students.isEmpty ? null : _scrollToDay,
                ),
                const SizedBox(height: 8),
                if (students.isEmpty)
                  EmptyState(
                    compact: true,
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
                      key: _dayKeys[i],
                      studentById: studentById,
                      now: now,
                    ),
              ],
            ),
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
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
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: 'Sonraki hafta',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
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
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primary, scheme.tertiary],
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.30),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Arka planda yarı saydam süs daireleri.
          Positioned(
            right: -40,
            top: -50,
            child: _Bubble(size: 160, color: onColor.withValues(alpha: 0.08)),
          ),
          Positioned(
            right: 50,
            bottom: -60,
            child: _Bubble(size: 110, color: onColor.withValues(alpha: 0.06)),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _Stat(
                      value: '${lessons.length}',
                      label: 'ders',
                      color: onColor,
                    ),
                    _StatDivider(color: onColor),
                    _Stat(
                      value: formatDuration(totalMinutes),
                      label: 'toplam',
                      color: onColor,
                    ),
                    _StatDivider(color: onColor),
                    _Stat(
                      value: '$studentCount',
                      label: 'öğrenci',
                      color: onColor,
                    ),
                  ],
                ),
                if (next != null && nextStudent != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: onColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isLive
                              ? Icons.podcasts
                              : Icons.notifications_active_outlined,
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
          ),
        ],
      ),
    );
  }
}

/// Özet kartındaki sayıların arasındaki ince dikey çizgi.
class _StatDivider extends StatelessWidget {
  const _StatDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      margin: const EdgeInsets.only(right: 16),
      color: color.withValues(alpha: 0.25),
    );
  }
}

/// Üstte günün saatine göre selamlama ve bugünün tarihi.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final (greeting, icon) = switch (now.hour) {
      >= 5 && < 12 => ('Günaydın', Icons.wb_sunny_outlined),
      >= 12 && < 18 => ('İyi günler', Icons.wb_cloudy_outlined),
      _ => ('İyi akşamlar', Icons.nightlight_outlined),
    };
    return Row(
      children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 8),
        Text(
          greeting,
          style: text.titleSmall?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        Flexible(
          child: Text(
            '  ·  ${weekdayName(now.weekday)}, ${formatDayMonth(now)}',
            overflow: TextOverflow.ellipsis,
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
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
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Uzun değerler ("6 sa 15 dk") alta kaymasın, gerekirse küçülsün.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: text.headlineSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              label,
              style: text.bodySmall?.copyWith(
                color: color.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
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
    this.onDayTap,
  });

  final DateTime monday;
  final List<LessonOccurrence> lessons;
  final DateTime now;

  /// Bir güne dokunulunca çağrılır (0 = Pazartesi).
  final ValueChanged<int>? onDayTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final date = DateTime(
                  monday.year,
                  monday.month,
                  monday.day + i,
                );
                final isToday = DateUtils.isSameDay(date, now);
                final count = lessons
                    .where((l) => l.rule.weekday == i + 1)
                    .length;
                final fg = isToday ? scheme.onPrimary : scheme.onSurface;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onDayTap == null ? null : () => onDayTap!(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: isToday
                          ? scheme.primary
                          : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: isToday
                          ? [
                              BoxShadow(
                                color: scheme.primary.withValues(alpha: 0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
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
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isToday
                                        ? scheme.onPrimary
                                        : scheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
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
    super.key,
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
              Container(
                width: 4,
                height: 18,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: isToday ? scheme.primary : scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                weekdayName(date.weekday),
                style: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isToday ? scheme.primary : null,
                ),
              ),
              const SizedBox(width: 8),
              // Dar ekranda (ör. "Pazartesi 21 Aralık" + "Bugün") taşmasın diye
              // tarih kısalabilir.
              Flexible(
                child: Text(
                  formatDayMonth(date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (isToday) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.free_breakfast_outlined,
                    size: 16,
                    color: scheme.outline,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Ders yok · boş gün',
                    style: text.bodySmall?.copyWith(color: scheme.outline),
                  ),
                ],
              ),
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
          borderRadius: BorderRadius.circular(18),
          side: isLive
              ? BorderSide(color: accent, width: 2)
              : BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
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
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      formatTime(lesson.end),
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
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
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (isLive)
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  '● CANLI',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              )
                            else
                              Text(
                                isPast
                                    ? 'Tamamlandı'
                                    : formatDuration(
                                        lesson.rule.durationMinutes,
                                      ),
                                style: text.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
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
