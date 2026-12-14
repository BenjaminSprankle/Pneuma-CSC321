import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/contact.dart';

// Keep an address usable when an external application cannot open it.
Future<void> showCopyDialog(
  BuildContext context, {
  required String title,
  required String text,
  String copyLabel = 'Copy link',
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: SelectableText(text),
    actions: [
      TextButton(
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: text));
          if (context.mounted) Navigator.pop(context);
        },
        child: Text(copyLabel),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  ),
);

class ContactButton extends StatelessWidget {
  const ContactButton({super.key});

  Future<void> _contact(BuildContext context) async {
    try {
      if (await launchUrl(Uri(scheme: 'mailto', path: contactEmail))) return;
    } catch (_) {
      // A browser/device may not have a configured email application.
    }
    if (!context.mounted) return;
    await showCopyDialog(
      context,
      title: 'Contact Pneuma',
      text: contactEmail,
      copyLabel: 'Copy email address',
    );
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => _contact(context),
    icon: const Icon(Icons.mail_outline),
    label: const Text('Contact and support'),
  );
}
