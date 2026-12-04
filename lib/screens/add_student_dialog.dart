import 'package:flutter/material.dart';

/// Yeni öğrenci diyaloğu. Ad zorunlu, Meet linki isteğe bağlı.
/// Sonucu (ad, link) paketi (record) olarak geri döndürür.
class AddStudentDialog extends StatefulWidget {
  const AddStudentDialog({super.key});

  @override
  State<AddStudentDialog> createState() => _AddStudentDialogState();
}

class _AddStudentDialogState extends State<AddStudentDialog> {
  final _nameController = TextEditingController();
  final _linkController = TextEditingController();
  String? _nameError;
  String? _linkError;

  @override
  void dispose() {
    _nameController.dispose();
    _linkController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final link = _linkController.text.trim();

    setState(() {
      _nameError = name.isEmpty ? 'Ad boş olamaz' : null;
      _linkError = link.isNotEmpty && !link.startsWith('https://')
          ? 'Link https:// ile başlamalı'
          : null;
    });
    if (_nameError != null || _linkError != null) return;

    Navigator.pop<(String, String?)>(context, (name, link.isEmpty ? null : link));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.person_add_alt_1),
      title: const Text('Yeni öğrenci'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Ad',
              prefixIcon: const Icon(Icons.person_outline),
              border: const OutlineInputBorder(),
              errorText: _nameError,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _linkController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Meet linki (isteğe bağlı)',
              hintText: 'https://meet.google.com/...',
              prefixIcon: const Icon(Icons.videocam_outlined),
              border: const OutlineInputBorder(),
              errorText: _linkError,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Ekle')),
      ],
    );
  }
}
