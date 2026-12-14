import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'contact_button.dart' show showCopyDialog;

class PolicyLinks extends StatelessWidget {
  const PolicyLinks({super.key});

  Future<void> _open(BuildContext context, String path) async {
    if (!kIsWeb || !['https', 'http'].contains(Uri.base.scheme)) {
      return;
    }
    final url = Uri.base.resolve(path);
    try {
      if (await launchUrl(url, webOnlyWindowName: '_blank')) return;
    } catch (_) {
      // Keep a usable address when the browser cannot open a new tab.
    }
    if (!context.mounted) return;
    await showCopyDialog(
      context,
      title: 'Open policy page',
      text: url.toString(),
    );
  }

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 4,
    runSpacing: 4,
    children: [
      for (final (label, path) in const [
        ('Privacy Policy', '/privacy/'),
        ('Rules and Terms', '/terms/'),
        ('Account deletion', '/delete-account/'),
        ('Child safety', '/child-safety/'),
        ('Support', '/support/'),
      ])
        TextButton(onPressed: () => _open(context, path), child: Text(label)),
    ],
  );
}
