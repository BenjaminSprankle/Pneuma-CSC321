import 'package:flutter/material.dart';

import '../widgets/screen_actions.dart';
import '../config/contact.dart';
import '../models/app_store.dart';

class AccountDeletionPanel extends StatelessWidget {
  const AccountDeletionPanel({super.key, required this.store});
  final AppStore store;

  Future<void> _confirm(BuildContext context) async {
    final proceed = await confirmAction(
      context,
      'Are you sure?',
      'Deleting your account is permanent and cannot be undone.',
      confirmLabel: 'Continue',
    );
    if (proceed != true || !context.mounted) return;
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _DeleteForeverDialog(),
    );
    if (password == null || !context.mounted) return;
    try {
      await store.deleteAccount(password);
    } catch (_) {
      // The store keeps a readable error and pending cleanup state on screen.
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (store.deletionPending) ...[
          Text(
            'Finish deleting your account',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(
            'Re-enter your password to finish or safely retry deletion. Keep this page open until it finishes. Any data already deleted cannot be restored.',
          ),
          const SizedBox(height: 16),
        ],
        if (store.deletingAccount) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
          Text(
            store.deletionProgress ?? 'Deleting your account…',
            semanticsLabel: store.deletionProgress,
          ),
        ] else ...[
          if (store.deletionPending && store.error != null) ...[
            Text(
              store.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            onPressed: store.canDeleteAccount && !store.loading && !store.saving
                ? () => _confirm(context)
                : null,
            icon: const Icon(Icons.delete_forever_outlined),
            label: Text(
              store.deletionPending
                  ? 'Finish deleting account'
                  : 'Delete account',
            ),
          ),
          if (!store.canDeleteAccount)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Account deletion is being prepared. For help, contact $contactEmail.',
              ),
            ),
        ],
      ],
    ),
  );
}

class _DeleteForeverDialog extends StatefulWidget {
  const _DeleteForeverDialog();
  @override
  State<_DeleteForeverDialog> createState() => _DeleteForeverDialogState();
}

class _DeleteForeverDialogState extends State<_DeleteForeverDialog> {
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Permanently delete your account?'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your profile, prayers, goals, comments, messages, likes, friendships, and memberships will be deleted. Circles you created and all their chat will be deleted for everyone. Other people’s posts keep any other places they were shared.',
            ),
            const SizedBox(height: 12),
            const Text(
              'A minimal security receipt prevents old sessions from restoring your account. After the operator confirms account deletion is complete, the receipt is kept for seven days and removed at the next manual review. Unfinished deletion locks remain until cleanup completes. Reports and content copies, moderation decisions, and restrictions remain until the operator manually removes them. Contact support about retained records. Keep this page open until deletion finishes.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _password,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Confirm your password',
              ),
              validator: (value) => value == null || value.isEmpty
                  ? 'Enter your password.'
                  : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.error,
          foregroundColor: Theme.of(context).colorScheme.onError,
        ),
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, _password.text);
          }
        },
        child: const Text('Delete forever'),
      ),
    ],
  );
}
