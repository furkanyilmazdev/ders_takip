import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Meet linkini panoya kopyalar ve kullanıcıya kısa bir bildirim gösterir.
Future<void> copyMeetLink(BuildContext context, String link) async {
  final messenger = ScaffoldMessenger.of(context);
  await Clipboard.setData(ClipboardData(text: link));
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    const SnackBar(content: Text('Meet linki panoya kopyalandı')),
  );
}
