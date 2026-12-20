import 'package:flutter/material.dart';

import '../logic/week_schedule.dart';
import '../models/lesson_rule.dart';
import '../models/student.dart';
import '../theme/app_theme.dart';
import '../utils/turkish_format.dart';

/// Formun sonucu: (öğrenci id, gün, başlangıç dakikası, süre dakikası)
typedef LessonDraft = (String, int, int, int);

/// Haftalık tekrar eden ders kuralı ekleme formu (alt sayfa).
class AddLessonSheet extends StatefulWidget {
  const AddLessonSheet({
    super.key,
    required this.students,
    this.existingRules = const [],
  });

  final List<Student> students;

  /// Çakışma kontrolü için mevcut haftalık dersler.
  final List<LessonRule> existingRules;

  @override
  State<AddLessonSheet> createState() => _AddLessonSheetState();
}

class _AddLessonSheetState extends State<AddLessonSheet> {
  late String _studentId = widget.students.first.id;
  int _weekday = DateTime.now().weekday;
  int _startMinutes = 19 * 60;
  int _duration = 60;

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _startMinutes ~/ 60,
        minute: _startMinutes % 60,
      ),
      helpText: 'Ders saati',
      cancelText: 'Vazgeç',
      confirmText: 'Tamam',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() => _startMinutes = picked.hour * 60 + picked.minute);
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
    final nameById = {for (final s in widget.students) s.id: s.name};

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Yeni ders',
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Bir kez tanımla, her hafta otomatik oluşsun.',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),

          const _Label('Öğrenci'),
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

          const _Label('Gün'),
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

          const _Label('Saat'),
          OutlinedButton.icon(
            onPressed: _pickTime,
            icon: const Icon(Icons.schedule),
            label: Text(
              formatMinutes(_startMinutes),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
          ),
          const SizedBox(height: 20),

          const _Label('Süre'),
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
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(Icons.event_repeat, color: accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${selected.name}\n'
                    'Her ${weekdayName(_weekday)} '
                    '${formatMinutes(_startMinutes)} – '
                    '${formatMinutes(_startMinutes + _duration)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Çakışma uyarısı: kaydetmeyi engellemez, sadece bilgilendirir.
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: conflicts.isEmpty
                ? const SizedBox(width: double.infinity)
                : Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: scheme.onErrorContainer,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Bu saatte başka ders var:\n'
                            '${conflicts.map((r) => '${nameById[r.studentId] ?? 'Silinmiş öğrenci'} · '
                                '${formatMinutes(r.startMinutes)}–'
                                '${formatMinutes(r.startMinutes + r.durationMinutes)}').join('\n')}',
                            style: TextStyle(
                              color: scheme.onErrorContainer,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _save,
            icon: Icon(conflicts.isEmpty ? Icons.check : Icons.warning_amber),
            label: Text(conflicts.isEmpty ? 'Dersi kaydet' : 'Yine de kaydet'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.labelLarge),
    );
  }
}
