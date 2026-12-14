import 'package:flutter/material.dart';

import '../models/app_store.dart';

// Keep page construction deferred until the Material route is built.
Future<T?> pushScreen<T>(BuildContext context, WidgetBuilder builder) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: builder));

// Wait for the server before a screen claims that a save succeeded.
Future<bool> saveAction(
  BuildContext context,
  AppStore store,
  VoidCallback action,
) async {
  action();
  final saved = await store.flush();
  if (!saved && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(store.error ?? 'Unable to save. Try again.')),
    );
  }
  return saved;
}

// Confirm destructive actions before changing a saved item.
Future<bool> confirmAction(
  BuildContext context,
  String title,
  String detail, {
  String confirmLabel = 'Confirm',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;
