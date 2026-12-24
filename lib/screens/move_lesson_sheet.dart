import 'package:flutter/material.dart';

import '../logic/week_schedule.dart';
import '../models/lesson_exception.dart';
import '../models/lesson_occurrence.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/turkish_format.dart';
import '../widgets/lesson_form.dart';

/// Formun sonucu: dersin alındığı gün ve başlangıç dakikası.
typedef MoveDraft = ({DateTime date, int startMinutes});

/// Tek bir dersi başka gün/saate alma formu (alt sayfa). Haftalık kural
/// değişmez.
class MoveLessonSheet extends StatefulWidget {
  const MoveLessonSheet({
    super.key,
    required this.lesson,
    required this.studentById,
    required this.rules,
    required this.exceptions,
  });

  final LessonOccurrence lesson;
  final Map<String, Student> studentById;

  /// Çakışma kontrolü için kayıtlı öğrencilerin dersleri ve istisnaları.
  final List<LessonRule> rules;
  final List<LessonException> exceptions;

  @override
  State<MoveLessonSheet> createState() => _MoveLessonSheetState();
}

class _MoveLessonSheetState extends State<MoveLessonSheet> {
  late DateTime _date = DateUtils.dateOnly(widget.lesson.start);
  late int _startMinutes = widget.lesson.startMinutes;

  void _shiftWeek(int weeks) => setState(
    () => _date = DateTime(_date.year, _date.month, _date.day + 7 * weeks),
  );

  Future<void> _pickTime() async {
    final picked = await pickLessonTime(context, _startMinutes);
    if (picked != null && mounted) setState(() => _startMinutes = picked);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final lesson = widget.lesson;
    final student = widget.studentById[lesson.rule.studentId]!;
    final monday = startOfWeek(_date);
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);
    final unchanged =
        DateUtils.isSameDay(_date, lesson.start) &&
        _startMinutes == lesson.startMinutes;
    final conflicts = findMoveConflicts(
      lesson,
      widget.rules,
      widget.exceptions,
      newDate: _date,
      newStartMinutes: _startMinutes,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            lesson.isCancelled ? 'Telafi saati' : 'Dersi ertele',
            style: text.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            '${student.name} · ${formatDayTime(lesson.originalStart)}\n'
            'Yalnızca bu ders değişir, haftalık düzen aynı kalır.',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),

          const FormLabel('Yeni gün'),
          Row(
            children: [
              IconButton(
                tooltip: 'Bir hafta geri',
                onPressed: () => _shiftWeek(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  formatRange(monday, sunday),
                  textAlign: TextAlign.center,
                  style: text.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Bir hafta ileri',
                onPressed: () => _shiftWeek(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < 7; i++)
                _dayChip(DateTime(monday.year, monday.month, monday.day + i)),
            ],
          ),
          const SizedBox(height: 20),

          const FormLabel('Yeni saat'),
          LessonTimeButton(startMinutes: _startMinutes, onPressed: _pickTime),
          const SizedBox(height: 24),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorForStudentId(student.id),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.update, color: AppTheme.ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${formatDayMonth(_date)} ${weekdayName(_date.weekday)}\n'
                    '${formatMinutes(_startMinutes)} – '
                    '${formatMinutes(_startMinutes + lesson.rule.durationMinutes)}',
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ConflictWarning(
            lines: [
              for (final o in conflicts)
                '${widget.studentById[o.rule.studentId]?.name ?? 'Silinmiş öğrenci'}'
                    ' · ${formatTime(o.start)}–${formatTime(o.end)}',
            ],
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: unchanged
                ? null
                : () => Navigator.pop<MoveDraft>(context, (
                    date: _date,
                    startMinutes: _startMinutes,
                  )),
            icon: Icon(conflicts.isEmpty ? Icons.check : Icons.warning_amber),
            label: Text(
              unchanged
                  ? 'Yeni gün ya da saat seç'
                  : conflicts.isEmpty
                  ? 'Yeni saati kaydet'
                  : 'Yine de kaydet',
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayChip(DateTime day) => ChoiceChip(
    label: Text('${weekdayShortName(day.weekday)} ${day.day}'),
    selected: DateUtils.isSameDay(day, _date),
    showCheckmark: false,
    onSelected: (_) => setState(() => _date = day),
  );
}
