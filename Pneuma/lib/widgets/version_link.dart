import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class VersionLink extends StatelessWidget {
  const VersionLink({super.key});
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () =>
        launchUrl(Uri.base.resolve('/whats-new/'), webOnlyWindowName: '_self'),
    child: const Text('V 0.94'),
  );
}
