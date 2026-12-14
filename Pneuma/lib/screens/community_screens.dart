import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../widgets/screen_actions.dart';
import '../config/contact.dart';
import '../models/app_store.dart';
import '../models/community_safety.dart';
import '../widgets/contact_button.dart';
import '../widgets/policy_links.dart';

const communityRulesText =
    '''Pneuma Community Rules and Community Terms
Version $communityRulesVersion

Pneuma is for adults aged 18 and over. Be respectful, including when beliefs differ. You are responsible for what you share; post only material you have permission to share.

Do not post harassment, bullying, discriminatory abuse, threats, encouragement of self-harm, sexually explicit material, illegal content, impersonation, spam, scams, or another person's private information without permission. Child sexual abuse and exploitation, grooming, and sexual solicitation of minors are strictly prohibited. Do not arrange illegal activity or exploit vulnerable people.

Prayer requests can contain sensitive religious, health, or family information. Ask permission before identifying someone else. Circle members can read Circle content; public content is visible to verified members. Reports include a copy of content for moderators.

We filter some objectionable text and review reports. Moderators may remove content, restrict posting, or restore access after review. Filters and human review can make mistakes. Report posts, profiles, comments, prayer updates, or Circle messages. Appeal to $contactEmail with a report reference or account ID. Do not send passwords or copies of child sexual abuse material.

Blocking hides a member's profile, posts, replies, and messages in your app and prevents direct friend requests, invitations, likes, and comments on each other's posts. Shared Circles remain shared: other members may see both people's messages. Quotes or screenshots may still reach you. Blocking does not erase copies already seen or downloaded. You can leave a Circle if needed.

Pneuma is not an emergency service. For immediate danger, contact local emergency services. Reports are not monitored continuously and no response time is guaranteed.

New members accept these Community Rules and Community Terms once when signing up. Contact support about restrictions, filter mistakes, or accounts believed to belong to minors. These Community Terms apply to your use of the community.''';

class CommunityRulesScreen extends StatelessWidget {
  const CommunityRulesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Community Rules')),
    body: const SingleChildScrollView(
      padding: EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(communityRulesText),
          SizedBox(height: 20),
          PolicyLinks(),
        ],
      ),
    ),
  );
}

class ReportContentButton extends StatelessWidget {
  const ReportContentButton({
    super.key,
    required this.store,
    required this.target,
  });
  final AppStore store;
  final ReportTarget target;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Report ${target.kind.name}',
    visualDensity: VisualDensity.compact,
    icon: const Icon(Icons.flag_outlined, size: 20),
    onPressed:
        !store.safety.ready || store.deletionPending || store.deletingAccount
        ? null
        : () async {
            final id = await showDialog<String>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _ReportDialog(store: store, target: target),
            );
            if (id != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Report submitted. Reference: $id')),
              );
            }
          },
  );
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.store, required this.target});
  final AppStore store;
  final ReportTarget target;
  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();
  String? _category;
  String? _error;
  bool _submitting = false;
  late final _reportId = widget.store.nextId();
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final id = await widget.store.safety.submitReport(
        widget.target,
        _category!,
        _note.text,
        reportId: _reportId,
      );
      if (context.mounted) Navigator.pop(context, id);
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error =
              'Report not confirmed. Wait 30 seconds, check your connection, and retry. If content was removed, contact $contactEmail.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_submitting,
    child: AlertDialog(
      title: Text('Report ${widget.target.kind.name}'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'A copy of this content and your explanation will go privately to moderators. For immediate danger, contact emergency services. Please allow 30 seconds between reports.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: reportCategories.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: _submitting ? null : (v) => _category = v,
                  validator: (v) => v == null ? 'Choose a category.' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _note,
                  enabled: !_submitting,
                  maxLength: 1000,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Brief explanation',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Add a short explanation.'
                      : null,
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Submitting…' : 'Submit report'),
        ),
      ],
    ),
  );
}

class BlockUserButton extends StatefulWidget {
  const BlockUserButton({super.key, required this.store, required this.id});
  final AppStore store;
  final String id;
  @override
  State<BlockUserButton> createState() => _BlockUserButtonState();
}

class _BlockUserButtonState extends State<BlockUserButton> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final blocked = widget.store.safety.blocked.contains(widget.id);
    return OutlinedButton.icon(
      icon: const Icon(Icons.block),
      label: Text(blocked ? 'Unblock member' : 'Block member'),
      onPressed: _busy || !widget.store.safety.ready
          ? null
          : () async {
              final confirmed = await confirmAction(
                context,
                blocked ? 'Unblock this member?' : 'Block this member?',
                blocked
                    ? 'Their content can appear again. Friendships are not restored. If they blocked you, their block still applies.'
                    : 'Their profile, posts, comments, and messages will be hidden. Your friendship will be removed and direct interactions prevented. Shared Circles remain shared; other members can see both people. Quotes and screenshots are not hidden.',
                confirmLabel: blocked ? 'Unblock' : 'Block',
              );
              if (confirmed != true || !mounted) return;
              setState(() => _busy = true);
              try {
                await widget.store.safety.setBlocked(widget.id, !blocked);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        blocked ? 'Member unblocked.' : 'Member blocked.',
                      ),
                    ),
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Unable to save the block change. Retry.'),
                    ),
                  );
                }
              } finally {
                if (mounted) setState(() => _busy = false);
              }
            },
    );
  }
}

class BlockedMembersList extends StatelessWidget {
  const BlockedMembersList({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Blocked people', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      if (store.safety.error != null)
        Text(store.safety.error!)
      else if (!store.safety.ready)
        const Text('Loading blocked people…')
      else if (store.safety.blocked.isEmpty)
        const Text('You haven’t blocked anyone.'),
      for (final id in store.safety.blocked)
        ListTile(
          key: ValueKey('blocked-member-$id'),
          contentPadding: EdgeInsets.zero,
          title: Text(store.blockedMemberName(id)),
          trailing: BlockUserButton(store: store, id: id),
        ),
    ],
  );
}

class CommunitySafetyScreen extends StatelessWidget {
  const CommunitySafetyScreen({super.key, required this.store});
  final AppStore store;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Community safety')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          ListTile(
            title: const Text('Community Rules'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                pushScreen(context, (_) => const CommunityRulesScreen()),
          ),
          if (store.safety.restricted) ...[
            const Text(
              'Your posting access is restricted. You can still report, block members, and delete your account.',
            ),
            Text(store.safety.restrictionReason ?? ''),
            SelectableText(
              'Appeal to $contactEmail. Account ID: ${store.currentUserId}',
            ),
          ],
          const SizedBox(height: 16),
          BlockedMembersList(store: store),
          if (store.safety.isModerator)
            ListTile(
              title: const Text('Moderator reports'),
              leading: const Icon(Icons.shield_outlined),
              onTap: () => pushScreen(
                context,
                (_) => ModeratorReportsScreen(store: store),
              ),
            ),
          const SizedBox(height: 16),
          const ContactButton(),
        ],
      ),
    ),
  );
}

class ModeratorReportsScreen extends StatefulWidget {
  const ModeratorReportsScreen({super.key, required this.store});
  final AppStore store;
  @override
  State<ModeratorReportsScreen> createState() => _ModeratorReportsScreenState();
}

class _ModeratorReportsScreenState extends State<ModeratorReportsScreen> {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _reports = [];
  bool _busy = false;
  bool _resolved = false;
  bool _more = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      if (reset) _reports.clear();
    });
    try {
      final page = await widget.store.safety.reports(
        resolved: _resolved,
        after: _reports.lastOrNull,
      );
      if (mounted) {
        setState(() {
          _reports.addAll(page.docs);
          _more = page.docs.length == 25;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Unable to load reports. Check connection and moderator access.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Moderator reports'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _busy ? null : () => _load(reset: true),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Review child-safety and imminent-danger reports first. Follow the moderation guide. Reports are allegations, not proof.',
        ),
        SwitchListTile(
          title: const Text('Resolved reports'),
          value: _resolved,
          onChanged: _busy
              ? null
              : (v) {
                  setState(() => _resolved = v);
                  _load(reset: true);
                },
        ),
        if (_error != null) Text(_error!),
        for (final row in _reports)
          ListTile(
            leading: Icon(
              [
                    'child_safety',
                    'violence',
                    'self_harm',
                  ].contains(row.data()['category'])
                  ? Icons.priority_high
                  : Icons.flag_outlined,
            ),
            title: Text(
              '${reportCategories[row.data()['category']]} · ${row.data()['kind']}',
            ),
            subtitle: Text(
              row.data()['explanation'],
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final changed = await pushScreen<bool>(
                context,
                (_) => _ModeratorReviewScreen(
                  store: widget.store,
                  report: CommunityReport(row.id, row.data()),
                ),
              );
              if (changed == true && mounted) _load(reset: true);
            },
          ),
        if (!_busy && _reports.isEmpty && _error == null)
          const Text('No reports in this view.'),
        if (_busy) const Center(child: CircularProgressIndicator()),
        if (!_busy && _more)
          OutlinedButton(onPressed: _load, child: const Text('Load more')),
      ],
    ),
  );
}

class _ModeratorReviewScreen extends StatefulWidget {
  const _ModeratorReviewScreen({required this.store, required this.report});
  final AppStore store;
  final CommunityReport report;
  @override
  State<_ModeratorReviewScreen> createState() => _ModeratorReviewScreenState();
}

class _ModeratorReviewScreenState extends State<_ModeratorReviewScreen> {
  Map<String, dynamic>? _current;
  bool _loaded = false;
  bool _loading = false;
  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    setState(() {
      _loading = true;
      _loaded = false;
      _error = null;
    });
    try {
      final source = await widget.store.safety.currentContent(
        widget.report.target,
      );
      if (mounted) {
        setState(() {
          _current = source.data();
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Unable to load current content. Check access and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  final _reason = TextEditingController();
  String _decision = 'dismiss';
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.report.data;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Review report'),
          actions: [
            IconButton(
              tooltip: 'Reload current content',
              onPressed: _busy || _loading ? null : _loadCurrent,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            SelectableText(
              'Reference: ${widget.report.id}\nTarget: ${widget.report.target.path}\nAuthor: ${data['targetAuthorId']}\nCategory: ${reportCategories[data['category']]}',
            ),
            const SizedBox(height: 16),
            Text('Reporter explanation: ${data['explanation']}'),
            const SizedBox(height: 16),
            const Text('Content at submission'),
            SelectableText('${data['title']}\n${data['text']}'),
            const SizedBox(height: 16),
            const Text('Current content'),
            if (_loading) const LinearProgressIndicator(),
            if (_loaded)
              SelectableText(
                _current == null
                    ? 'This item has already been deleted.'
                    : '${_current?['title'] ?? _current?['name'] ?? ''}\n${_current?['description'] ?? _current?['bio'] ?? _current?['text'] ?? ''}',
              ),
            const SizedBox(height: 24),
            if (data['status'] == 'resolved')
              SelectableText(
                'Decision: ${data['decision']}\nReason: ${data['note']}\nModerator: ${data['moderatorId']}',
              ),
            ...[
              const Text(
                'Removal redacts this item. Restriction prevents new posts and interactions; existing content needs separate review.',
              ),
              DropdownButtonFormField<String>(
                initialValue: _decision,
                decoration: const InputDecoration(labelText: 'Decision'),
                items: const [
                  DropdownMenuItem(
                    value: 'dismiss',
                    child: Text('Resolve without removal'),
                  ),
                  DropdownMenuItem(
                    value: 'remove',
                    child: Text('Remove reported content'),
                  ),
                  DropdownMenuItem(
                    value: 'remove_restrict',
                    child: Text('Remove content and restrict author'),
                  ),
                  DropdownMenuItem(
                    value: 'restrict',
                    child: Text('Restrict author’s posting access'),
                  ),
                  DropdownMenuItem(
                    value: 'restore',
                    child: Text('Restore author’s posting access'),
                  ),
                ],
                onChanged: _busy ? null : (v) => setState(() => _decision = v!),
              ),
              TextField(
                controller: _reason,
                enabled: !_busy,
                maxLength: 1000,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Reason and relevant rule',
                ),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              FilledButton(
                onPressed: _busy || !_loaded
                    ? null
                    : () async {
                        if (_reason.text.trim().isEmpty) {
                          setState(
                            () => _error =
                                'Record a reason and the relevant rule.',
                          );
                          return;
                        }
                        final confirm = await confirmAction(
                          context,
                          'Apply this decision?',
                          '$_decision\n${_reason.text.trim()}',
                          confirmLabel: 'Apply',
                        );
                        if (confirm != true || !mounted) return;
                        setState(() {
                          _busy = true;
                          _error = null;
                        });
                        try {
                          await widget.store.safety.moderate(
                            widget.report,
                            _decision,
                            _reason.text,
                            reviewedContent: _current,
                          );
                          if (context.mounted) Navigator.pop(context, true);
                        } catch (_) {
                          if (mounted) {
                            setState(() {
                              _busy = false;
                              _error = 'Decision not confirmed. Reload the content and queue; check access before retrying.';
                            });
                          }
                        }
                      },
                child: Text(_busy ? 'Applying…' : 'Apply decision'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
