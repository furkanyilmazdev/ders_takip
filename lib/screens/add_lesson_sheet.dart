import 'package:flutter/material.dart';

import '../logic/availability.dart';
import '../logic/week_schedule.dart';
import '../models/lesson_exception.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/turkish_format.dart';
import '../widgets/lesson_form.dart';

/// Formun sonucu: (öğrenci id, gün, başlangıç dakikası, süre dakikası)
typedef LessonDraft = (String, int, int, int);

/// Haftalık tekrar eden ders kuralı ekleme formu (alt sayfa).
class AddLessonSheet extends StatefulWidget {
  const AddLessonSheet({
    super.key,
    required this.students,
    this.existingRules = const [],
    this.exceptions = const [],
  });

  final List<Student> students;

  /// Çakışma kontrolü için mevcut haftalık dersler.
  final List<LessonRule> existingRules;

  /// Ertelenmiş derslerin yeni saatleri de çakışma sayılır.
  final List<LessonException> exceptions;

  @override
  State<AddLessonSheet> createState() => _AddLessonSheetState();
}

class _AddLessonSheetState extends State<AddLessonSheet> {
  late String _studentId = widget.students.first.id;
  int _weekday = DateTime.now().weekday;
  int _startMinutes = 19 * 60;
  int _duration = 60;

  Future<void> _pickTime() async {
    final picked = await pickLessonTime(context, _startMinutes);
    if (picked != null && mounted) setState(() => _startMinutes = picked);
  }

  void _save() {
    final LessonDraft draft = (_studentId, _weekday, _startMinutes, _duration);
    Navigator.pop(context, draft);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final selected = widget.students.firstWhere(
      (s) => s.id == _studentId,
      orElse: () => widget.students.first,
    );
    final accent = colorForStudentId(selected.id);
    final conflicts = findConflicts(
      widget.existingRules,
      weekday: _weekday,
      startMinutes: _startMinutes,
      durationMinutes: _duration,
    );
    final movedConflicts = findConflicts(
      upcomingMovedLessons(
        widget.existingRules,
        widget.exceptions,
        DateTime.now(),
      ),
      weekday: _weekday,
      startMinutes: _startMinutes,
      durationMinutes: _duration,
    );
    final movedDates = {for (final e in widget.exceptions) e.id: e.newDate};
    final hasConflict = conflicts.isNotEmpty || movedConflicts.isNotEmpty;
    final nameById = {for (final s in widget.students) s.id: s.name};

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Yeni ders', style: text.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Bir kez tanımla, her hafta otomatik oluşsun.',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),

          const FormLabel('Öğrenci'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in widget.students)
                ChoiceChip(
                  label: Text(s.name),
                  selected: s.id == _studentId,
                  onSelected: (_) => setState(() => _studentId = s.id),
                ),
            ],
          ),
          const SizedBox(height: 20),

          const FormLabel('Gün'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var day = DateTime.monday; day <= DateTime.sunday; day++)
                ChoiceChip(
                  label: Text(weekdayShortName(day)),
                  selected: day == _weekday,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _weekday = day),
                ),
            ],
          ),
          const SizedBox(height: 20),

          const FormLabel('Saat'),
          LessonTimeButton(startMinutes: _startMinutes, onPressed: _pickTime),
          const SizedBox(height: 20),

          const FormLabel('Süre'),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 45, label: Text('45 dk')),
              ButtonSegment(value: 60, label: Text('1 sa')),
              ButtonSegment(value: 90, label: Text('1,5 sa')),
              ButtonSegment(value: 120, label: Text('2 sa')),
            ],
            selected: {_duration},
            onSelectionChanged: (values) =>
                setState(() => _duration = values.first),
          ),
          const SizedBox(height: 24),

          // Canlı önizleme: kullanıcı neyi kaydedeceğini görür.
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_repeat, color: AppTheme.ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${selected.name}\n'
                    'Her ${weekdayName(_weekday)} '
                    '${formatMinutes(_startMinutes)} – '
                    '${formatMinutes(_startMinutes + _duration)}',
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
              for (final r in conflicts)
                '${nameById[r.studentId] ?? 'Silinmiş öğrenci'} · '
                    '${formatMinutes(r.startMinutes)}–'
                    '${formatMinutes(r.startMinutes + r.durationMinutes)}',
              // Ertelenmiş ders tek seferliktir; hangi gün olduğu yazılır.
              for (final r in movedConflicts)
                '${nameById[r.studentId] ?? 'Silinmiş öğrenci'} · '
                    '${formatDayMonth(movedDates[r.id]!)} '
                    '${formatMinutes(r.startMinutes)}–'
                    '${formatMinutes(r.startMinutes + r.durationMinutes)} '
                    '(ertelenmiş)',
            ],
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _save,
            icon: Icon(hasConflict ? Icons.warning_amber : Icons.check),
            label: Text(hasConflict ? 'Yine de kaydet' : 'Dersi kaydet'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
      ),
    );
  }
}
