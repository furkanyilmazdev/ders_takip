import 'package:flutter/material.dart';

import '../utils/turkish_format.dart';

// Ders ekleme ve ders erteleme formlarının ortak parçaları.

/// 24 saatlik saat seçici; vazgeçilirse null döner.
Future<int?> pickLessonTime(BuildContext context, int startMinutes) async {
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: startMinutes ~/ 60, minute: startMinutes % 60),
    helpText: 'Ders saati',
    cancelText: 'Vazgeç',
    confirmText: 'Tamam',
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  return picked == null ? null : picked.hour * 60 + picked.minute;
}

class FormLabel extends StatelessWidget {
  const FormLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

/// Seçili saati gösteren, dokununca saat seçiciyi açan düğme.
class LessonTimeButton extends StatelessWidget {
  const LessonTimeButton({
    super.key,
    required this.startMinutes,
    required this.onPressed,
  });

  final int startMinutes;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.schedule),
      label: Text(
        formatMinutes(startMinutes),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
    );
  }
}

/// Çakışma uyarısı: kaydetmeyi engellemez, sadece bilgilendirir.
/// [lines] boşsa yer kaplamaz.
class ConflictWarning extends StatelessWidget {
  const ConflictWarning({super.key, required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      child: lines.isEmpty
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
                      'Bu saatte başka ders var:\n${lines.join('\n')}',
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
    );
  }
}
