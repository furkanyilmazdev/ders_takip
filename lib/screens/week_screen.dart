import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../data/sample_data.dart';
import '../logic/week_schedule.dart';
import '../models/lesson_exception.dart';
import '../models/lesson_occurrence.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/clipboard.dart';
import '../utils/turkish_format.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_title.dart';
import 'add_lesson_sheet.dart';
import 'move_lesson_sheet.dart';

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
      exceptions: ref.read(lessonExceptionsProvider).value ?? const [],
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

  /// Hafta haritasında güne dokununca ilgili güne kaydırmak için her günün anahtarı.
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
    final exceptionsAsync = ref.watch(lessonExceptionsProvider);

    final error =
        studentsAsync.error ?? rulesAsync.error ?? exceptionsAsync.error;
    if (error != null) return Center(child: Text('Hata: $error'));
    final students = studentsAsync.value;
    final rules = rulesAsync.value;
    final exceptions = exceptionsAsync.value;
    if (students == null || rules == null || exceptions == null) {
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
    final lessons = buildWeek(shownDay, activeRules, exceptions);
    final next = findNextLesson(now, activeRules, exceptions);

    return CustomScrollView(
      // İki sekme aynı anda ağaçta olduğu için ikisi de iOS'un ortak
      // kaydırma denetleyicisine bağlanmasın.
      primary: false,
      slivers: [
        SliverAppBar(
          pinned: true,
          toolbarHeight: AppTheme.toolbarHeight,
          title: PageTitle(
            title: switch (_weekOffset) {
              0 => 'Bu Hafta',
              1 => 'Gelecek Hafta',
              -1 => 'Geçen Hafta',
              _ => 'Program',
            },
            subtitle: formatRange(monday, sunday),
          ),
          actions: [
            if (_weekOffset != 0)
              IconButton(
                tooltip: 'Bu haftaya dön',
                onPressed: () => setState(() => _weekOffset = 0),
                icon: const Icon(Icons.today),
              ),
            IconButton(
              tooltip: 'Önceki hafta',
              onPressed: () => setState(() => _weekOffset--),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Sonraki hafta',
              onPressed: () => setState(() => _weekOffset++),
              icon: const Icon(Icons.chevron_right),
            ),
            const SizedBox(width: 8),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          // 7 gün az olduğundan hepsi tek sütunda kurulur; böylece hafta
          // haritasından henüz ekranda olmayan bir güne de kaydırılabilir.
          sliver: SliverToBoxAdapter(
            child: students.isEmpty
                ? EmptyState(
                    icon: Icons.calendar_month_outlined,
                    title: 'Programın boş',
                    message:
                        'Önce öğrenci ekle, sonra "her Salı 19:00" gibi '
                        'haftalık dersler tanımla. Dersler her hafta '
                        'kendiliğinden oluşur.',
                    action: FilledButton.icon(
                      onPressed: () => loadSampleData(ref),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Örnek verilerle doldur'),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_weekOffset == 0 && next != null) ...[
                        _NextLessonCard(
                          lesson: next,
                          student: studentById[next.rule.studentId]!,
                          now: now,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _WeekMap(
                        monday: monday,
                        // İptal edilen dersler haritaya ve toplamlara girmez.
                        lessons: lessons.where((l) => !l.isCancelled).toList(),
                        now: now,
                        onDayTap: _scrollToDay,
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < 7; i++)
                        _DaySection(
                          key: _dayKeys[i],
                          date: DateTime(
                            monday.year,
                            monday.month,
                            monday.day + i,
                          ),
                          lessons: lessons
                              .where((l) => l.start.weekday == i + 1)
                              .toList(),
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

/// Sıradaki (ya da şu an süren) ders, öğrencinin renginde büyük kart.
class _NextLessonCard extends StatelessWidget {
  const _NextLessonCard({
    required this.lesson,
    required this.student,
    required this.now,
  });

  final LessonOccurrence lesson;
  final Student student;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isLive = !lesson.start.isAfter(now);
    final link = student.meetLink;
    final soft = AppTheme.ink.withValues(alpha: 0.78);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      decoration: BoxDecoration(
        color: colorForStudentId(student.id),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isLive
                      ? 'Şu an derste'
                      : 'Sıradaki ders · ${formatTimeUntil(now, lesson.start)}',
                  style: text.labelLarge?.copyWith(color: soft),
                ),
                const SizedBox(height: 4),
                Text(
                  student.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.headlineMedium?.copyWith(
                    color: AppTheme.ink,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${weekdayName(lesson.start.weekday)} '
                  '${formatTime(lesson.start)}–${formatTime(lesson.end)}',
                  style: text.titleMedium?.copyWith(color: AppTheme.ink),
                ),
                if (isLive) ...[
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: LinearProgressIndicator(
                      value:
                          now.difference(lesson.start).inSeconds /
                          lesson.end.difference(lesson.start).inSeconds,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(4),
                      color: AppTheme.ink,
                      backgroundColor: AppTheme.ink.withValues(alpha: 0.18),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (link != null)
            IconButton.filled(
              tooltip: 'Meet linkini kopyala',
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.ink,
                foregroundColor: Colors.white,
                minimumSize: const Size.square(52),
              ),
              icon: const Icon(Icons.videocam_outlined),
              onPressed: () => copyMeetLink(context, link),
            ),
        ],
      ),
    );
  }
}

/// Hafta haritası: 7 gün yan yana, dersler saatine ve süresine göre yerleşir.
/// Haftanın yoğun ve boş yerleri tek bakışta görünür; güne dokununca o günün
/// bölümüne kaydırılır.
class _WeekMap extends StatelessWidget {
  const _WeekMap({
    required this.monday,
    required this.lessons,
    required this.now,
    required this.onDayTap,
  });

  final DateTime monday;
  final List<LessonOccurrence> lessons;
  final DateTime now;

  /// Bir güne dokunulunca çağrılır (0 = Pazartesi).
  final ValueChanged<int> onDayTap;

  static const double _trackHeight = 116;
  static const double _hourWidth = 28;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hourStyle = text.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      height: 1,
    );

    // Harita en az 09–21 arasını gösterir; dışarıda ders varsa genişler.
    var from = 9 * 60;
    var to = 21 * 60;
    for (final l in lessons) {
      final start = l.startMinutes;
      from = min(from, start ~/ 60 * 60);
      to = max(to, ((start + l.rule.durationMinutes) / 60).ceil() * 60);
    }
    to = min(to, 24 * 60);
    final totalMinutes = lessons.fold<int>(
      0,
      (sum, l) => sum + l.rule.durationMinutes,
    );
    final studentCount = lessons.map((l) => l.rule.studentId).toSet().length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SizedBox(
                  width: _hourWidth,
                  height: _trackHeight,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final m in [from, (from + to) ~/ 2, to])
                        Text(
                          (m ~/ 60).toString().padLeft(2, '0'),
                          style: hourStyle,
                        ),
                    ],
                  ),
                ),
                for (var i = 0; i < 7; i++)
                  Expanded(child: _buildDay(context, i, from, to)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              lessons.isEmpty
                  ? 'Bu hafta ders yok'
                  : '${lessons.length} ders · ${formatDuration(totalMinutes)} · '
                        '$studentCount öğrenci',
              textAlign: TextAlign.center,
              style: text.titleMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDay(BuildContext context, int index, int from, int to) {
    final scheme = Theme.of(context).colorScheme;
    final date = DateTime(monday.year, monday.month, monday.day + index);
    final isToday = DateUtils.isSameDay(date, now);
    final dayLessons = lessons
        .where((l) => l.start.weekday == index + 1)
        .toList();
    final fg = isToday ? AppTheme.ink : scheme.onSurface;
    // Kenar payı, ilk ve son saatteki dersler yuvarlak köşede kırpılmasın diye.
    const inset = 5.0;
    double y(int minutes) =>
        inset +
        ((minutes - from) / (to - from)).clamp(0.0, 1.0) *
            (_trackHeight - 2 * inset);
    final nowMinutes = now.hour * 60 + now.minute;

    return Semantics(
      button: true,
      label:
          '${weekdayName(index + 1)} ${formatDayMonth(date)}, '
          '${dayLessons.isEmpty ? 'ders yok' : '${dayLessons.length} ders'}',
      excludeSemantics: true,
      onTap: () => onDayTap(index),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onDayTap(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: isToday ? AppTheme.marker : null,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      weekdayShortName(index + 1),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        color: isToday ? fg : scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${date.day}',
                      style: TextStyle(
                        fontFamily: AppTheme.displayFont,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: _trackHeight,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Stack(
                  children: [
                    for (final l in dayLessons)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: y(l.startMinutes),
                        height: max(
                          6,
                          y(l.startMinutes + l.rule.durationMinutes) -
                              y(l.startMinutes) -
                              1,
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colorForStudentId(l.rule.studentId),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    // Bugünün sütununda şu anki saat çizgisi.
                    if (isToday && nowMinutes >= from && nowMinutes <= to)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: y(nowMinutes) - 1,
                        height: 2,
                        child: ColoredBox(color: scheme.onSurface),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bir gün: solda büyük tarih, sağda gün adı ve ders kartları.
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday ? AppTheme.marker : scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${date.day}',
              style: text.titleLarge?.copyWith(
                color: isToday
                    ? AppTheme.ink
                    : lessons.isEmpty
                    ? scheme.onSurfaceVariant
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      Text(weekdayName(date.weekday), style: text.titleMedium),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          [
                            if (isToday) 'Bugün',
                            if (lessons.isEmpty) 'ders yok',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final lesson in lessons)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _LessonCard(
                      lesson: lesson,
                      student: studentById[lesson.rule.studentId]!,
                      now: now,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Öğrencinin renginde ders kartı; bitmiş dersin rengi soluklaşır, iptal
/// edilen ders renksiz ve üstü çizili görünür.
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
    final color = colorForStudentId(student.id);
    final isCancelled = lesson.isCancelled;
    final isPast = lesson.end.isBefore(now);
    final isLive =
        !isCancelled && !lesson.start.isAfter(now) && lesson.end.isAfter(now);
    final link = student.meetLink;
    final fg = isCancelled
        ? scheme.onSurfaceVariant
        : isPast
        ? scheme.onSurface
        : AppTheme.ink;
    final status = isCancelled
        ? 'İptal edildi'
        : isPast
        ? 'Tamamlandı'
        : isLive
        ? 'Şu an derste'
        : formatDuration(lesson.rule.durationMinutes);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 0, 10),
      decoration: BoxDecoration(
        color: isCancelled
            ? scheme.surfaceContainer
            : isPast
            ? color.withValues(alpha: 0.22)
            : color,
        borderRadius: BorderRadius.circular(18),
        border: isLive ? Border.all(color: scheme.onSurface, width: 2) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(
                    color: fg,
                    decoration: isCancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatTime(lesson.start)}–${formatTime(lesson.end)} · '
                  '$status',
                  style: text.bodyMedium?.copyWith(
                    color: fg.withValues(alpha: 0.8),
                    fontWeight: isLive ? FontWeight.w700 : null,
                  ),
                ),
                if (lesson.isMoved)
                  Text(
                    'Asıl saati: ${formatDayTime(lesson.originalStart)}',
                    style: text.bodySmall?.copyWith(
                      color: fg.withValues(alpha: 0.8),
                    ),
                  ),
              ],
            ),
          ),
          if (link != null && !isCancelled)
            IconButton(
              tooltip: 'Meet linkini kopyala',
              icon: Icon(Icons.videocam_outlined, color: fg),
              onPressed: () => copyMeetLink(context, link),
            ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'Seçenekler',
            iconColor: fg,
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              _menuItem(
                Icons.update,
                isCancelled
                    ? 'Telafi saati ver'
                    : lesson.isMoved
                    ? 'Yeni saatini değiştir'
                    : 'Bu dersi ertele',
                () => _move(context, ref),
              ),
              if (!isCancelled)
                _menuItem(
                  Icons.event_busy_outlined,
                  'Bu dersi iptal et',
                  () => _cancel(context, ref),
                ),
              if (lesson.exception != null)
                _menuItem(
                  Icons.undo,
                  isCancelled ? 'İptali geri al' : 'Asıl saatine al',
                  () => _change(context, ref, null, 'asıl saatine alındı'),
                ),
              _menuItem(
                Icons.delete_outline,
                'Haftalık dersi sil',
                () => _deleteRule(context, ref, lesson.rule),
              ),
            ],
          ),
        ],
      ),
    );
  }

  PopupMenuItem<VoidCallback> _menuItem(
    IconData icon,
    String label,
    VoidCallback action,
  ) => PopupMenuItem(
    value: action,
    child: ListTile(
      leading: Icon(icon),
      title: Text(label),
      contentPadding: EdgeInsets.zero,
    ),
  );

  void _cancel(BuildContext context, WidgetRef ref) => _change(
    context,
    ref,
    LessonException.cancelled(
      ruleId: lesson.rule.id,
      originalDate: lesson.originalStart,
    ),
    '${formatDayTime(lesson.start)} iptal edildi',
  );

  Future<void> _move(BuildContext context, WidgetRef ref) async {
    final students = ref.read(studentsProvider).value ?? const <Student>[];
    final studentById = {for (final s in students) s.id: s};
    final rules = ref.read(lessonRulesProvider).value ?? const <LessonRule>[];
    final draft = await showModalBottomSheet<MoveDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => MoveLessonSheet(
        lesson: lesson,
        studentById: studentById,
        rules: rules
            .where((r) => studentById.containsKey(r.studentId))
            .toList(),
        exceptions: ref.read(lessonExceptionsProvider).value ?? const [],
      ),
    );
    if (draft == null || !context.mounted) return;

    // Asıl gün ve saat seçildiyse istisnaya gerek kalmaz.
    final isOriginal =
        DateUtils.isSameDay(draft.date, lesson.originalStart) &&
        draft.startMinutes == lesson.rule.startMinutes;
    if (isOriginal) {
      _change(context, ref, null, 'asıl saatine alındı');
      return;
    }
    _change(
      context,
      ref,
      LessonException.moved(
        ruleId: lesson.rule.id,
        originalDate: lesson.originalStart,
        newDate: draft.date,
        newStartMinutes: draft.startMinutes,
      ),
      'yeni saat: ${formatDayMonth(draft.date)} '
      '${weekdayName(draft.date.weekday)} ${formatMinutes(draft.startMinutes)}',
    );
  }

  /// Dersin istisnasını [next] yapar (null: asıl saatine döner) ve önceki
  /// haline döndüren "Geri al" ile bilgi verir.
  void _change(
    BuildContext context,
    WidgetRef ref,
    LessonException? next,
    String message,
  ) {
    final notifier = ref.read(lessonExceptionsProvider.notifier);
    final previous = lesson.exception;
    if (next != null) {
      notifier.save(next);
    } else if (previous != null) {
      notifier.remove(previous);
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${student.name} · $message'),
          action: SnackBarAction(
            label: 'Geri al',
            onPressed: () => previous != null
                ? notifier.save(previous.restamped(deleted: false))
                : notifier.remove(next!),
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
