import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Meet linkini panoya kopyalar ve kullanıcıya kısa bir bildirim gösterir.
Future<void> copyMeetLink(
  BuildContext context,
  String link, {
  String message = 'Meet linki panoya kopyalandı',
}) async {
  final messenger = ScaffoldMessenger.of(context);
  await Clipboard.setData(ClipboardData(text: link));
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message)));
}

/// Meet linkini Meet uygulamasında, yoksa tarayıcıda açar. Açılamazsa link
/// boşa gitmesin diye panoya kopyalanır.
Future<void> openMeetLink(BuildContext context, String link) async {
  var opened = false;
  final uri = Uri.tryParse(link);
  if (uri != null) {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      opened = false;
    }
  }
  if (opened || !context.mounted) return;
  await copyMeetLink(
    context,
    link,
    message: 'Link açılamadı, panoya kopyalandı',
  );
}
