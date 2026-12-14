// Profiles, friendships, and mixed requests share one store interface.
import 'package:flutter/material.dart';

import '../widgets/screen_actions.dart';

import 'package:url_launcher/url_launcher.dart';

import '../models/community_safety.dart';
import 'community_screens.dart';
import '../models/app_store.dart';
import '../widgets/notification_dot.dart';
import '../models/own_comment_page.dart';
import '../widgets/post_card.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/pneuma_icons.dart';
import '../widgets/profile_picture_picker.dart';
import '../widgets/contact_button.dart';
import '../widgets/policy_links.dart';
import 'post_screens.dart';
import 'account_deletion_screen.dart';
import 'notification_settings_screen.dart';

void openProfile(BuildContext context, AppStore store, String id) {
  pushScreen(context, (_) => ProfileScreen(store: store, id: id));
}

class AccountPage extends StatefulWidget {
  const AccountPage({
    super.key,
    required this.store,
    required this.themeMode,
    required this.onThemeChanged,
  });
  final AppStore store;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  static const _fundraiserUrl = 'https://gofund.me/efb2c0a76';
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.store.profile.name);
  late final _bio = TextEditingController(text: widget.store.profile.bio);
  late String _avatarCharacter = widget.store.profile.avatarCharacter;
  late int _avatarColor = widget.store.profile.avatarColor;

  Future<void> _openFundraiser() async {
    try {
      if (await launchUrl(
        Uri.parse(_fundraiserUrl),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      )) {
        return;
      }
    } catch (_) {
      // Keep the link available if the device cannot open a browser.
    }
    if (!mounted) return;
    await showCopyDialog(
      context,
      title: 'Support us on GoFundMe',
      text: _fundraiserUrl,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Your account', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        ProfilePicturePicker(
          character: _avatarCharacter,
          color: _avatarColor,
          onChanged: (character, color) => setState(() {
            _avatarCharacter = character;
            _avatarColor = color;
          }),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _name,
          maxLength: 50,
          decoration: const InputDecoration(labelText: 'Name'),
          validator: (value) =>
              value == null || value.trim().isEmpty ? 'Add your name.' : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _bio,
          maxLength: 500,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Bio'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
            if (!_form.currentState!.validate() || widget.store.saving) return;
            if (!await saveAction(
                  context,
                  widget.store,
                  () => widget.store.saveProfile(
                    _name.text,
                    _bio.text,
                    _avatarCharacter,
                    _avatarColor,
                  ),
                ) ||
                !context.mounted) {
              return;
            }
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Saved.')));
          },
          child: const Text('Save profile'),
        ),
        const SizedBox(height: 24),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(PneumaIcons.circles),
          title: ActivityLabel(
            label: 'Friends, requests, and posts',
            visible: widget.store.homeActivity.requestsUnread(widget.store),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              pushScreen(context, (_) => FriendsScreen(store: widget.store)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.volunteer_activism_outlined),
          title: const Text('Support us on GoFundMe'),
          trailing: const Icon(Icons.open_in_new),
          onTap: _openFundraiser,
        ),
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 16),
        Text('Settings', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 20),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Dark mode'),
          subtitle: const Text('Saved to your account.'),
          value: widget.themeMode == ThemeMode.dark,
          onChanged: widget.store.saving
              ? null
              : (dark) async {
                  widget.onThemeChanged(
                    dark ? ThemeMode.dark : ThemeMode.light,
                  );
                  await saveAction(
                    context,
                    widget.store,
                    () => widget.store.saveDarkMode(dark),
                  );
                },
        ),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Notifications'),
          subtitle: const Text('In-app alerts, Circles, and people'),
          leading: const Icon(Icons.notifications_outlined),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => pushScreen(
            context,
            (_) => NotificationSettingsScreen(store: widget.store),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Community safety and blocked members'),
          leading: const Icon(Icons.shield_outlined),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => pushScreen(
            context,
            (_) => CommunitySafetyScreen(store: widget.store),
          ),
        ),
        if (widget.store.safety.restricted)
          Text(
            widget.store.safety.restrictionReason ??
                'Your posting access is restricted. Contact support to appeal.',
          ),
        const SizedBox(height: 24),
        AccountDeletionPanel(store: widget.store),
        const SizedBox(height: 16),
        const ContactButton(),
        const PolicyLinks(),
        TextButton(
          onPressed: () => showLicensePage(
            context: context,
            applicationName: 'Pneuma',
            applicationVersion: 'V 0.93',
          ),
          child: const Text('Open-source licenses'),
        ),
      ],
    ),
  );
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.store, required this.id});
  final AppStore store;
  final String id;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      if (!store.safety.ready || store.safety.hides(id)) {
        return Scaffold(
          appBar: AppBar(title: const Text('Profile unavailable')),
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  store.safety.ready
                      ? 'This profile is hidden because of a block.'
                      : 'Checking community safety…',
                ),
                if (store.safety.blocked.contains(id))
                  BlockUserButton(store: store, id: id),
              ],
            ),
          ),
        );
      }
      final person = store.person(id);
      final friend = store.friends.contains(id);
      final publicPosts =
          store.publicPosts.where((post) => post.authorId == id).toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(child: ProfileAvatar(person: person, radius: 36)),
            const SizedBox(height: 16),
            Text(
              person.name,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text(person.bio.isEmpty ? 'No bio yet.' : person.bio),
            const SizedBox(height: 24),
            if (id != store.currentUserId) ...[
              Row(
                children: [
                  Expanded(
                    child: BlockUserButton(store: store, id: id),
                  ),
                  ReportContentButton(
                    store: store,
                    target: ReportTarget(ReportKind.profile, id),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (friend)
                OutlinedButton(
                  onPressed: () async {
                    if (await confirmAction(
                      context,
                      'Unfriend ${person.name}?',
                      'You can send another request later.',
                    )) {
                      store.unfriend(id);
                    }
                  },
                  child: const Text('Friends · Unfriend'),
                )
              else if (store.incomingFriends.contains(id))
                FilledButton(
                  onPressed: () => store.answerFriend(id, true),
                  child: const Text('Accept friend request'),
                )
              else
                FilledButton(
                  onPressed: store.outgoingFriends.contains(id)
                      ? null
                      : () => store.requestFriend(id),
                  child: Text(
                    store.outgoingFriends.contains(id)
                        ? 'Request sent'
                        : 'Send friend request',
                  ),
                ),
              const SizedBox(height: 24),
            ],
            if (friend || id == store.currentUserId) ...[
              const Text('Most recently created public goal or prayer'),
              const SizedBox(height: 12),
              if (publicPosts.isEmpty)
                const EmptyState('No public item yet.')
              else
                PostCard(
                  store: store,
                  post: publicPosts.first,
                  onOpen: () => openPost(context, store, publicPosts.first),
                  onProfile: (personId) =>
                      openProfile(context, store, personId),
                ),
            ],
          ],
        ),
      );
    },
  );
}

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key, required this.store});
  final AppStore store;
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  int _tab = 0;
  int _deleteTab = 0;
  String _search = '';
  String? _deletingId;

  Future<void> _deletePost(Post post) async {
    if (_deletingId != null || widget.store.saving) return;
    setState(() => _deletingId = post.id);
    try {
      final confirmed = await confirmPostDeletion(context);
      if (!confirmed || !mounted) return;
      final deleted = await saveAction(
        context,
        widget.store,
        () => widget.store.deletePost(post),
      );
      if (deleted && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Post deleted.')));
      }
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  Widget _requestActions(String label, ValueChanged<bool> answer) => Wrap(
    spacing: 8,
    children: [
      FilledButton(onPressed: () => answer(true), child: Text(label)),
      TextButton(onPressed: () => answer(false), child: const Text('Decline')),
    ],
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final store = widget.store;
      final ownPosts =
          store.posts
              .where(
                (post) => post.authorId == store.currentUserId && !post.draft,
              )
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return Scaffold(
        appBar: AppBar(title: const Text('Friends, requests, and posts')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 0,
                  label: ActivityLabel(
                    label: 'Friends',
                    visible: store.homeActivity.requestsUnread(store),
                  ),
                ),
                ButtonSegment(
                  value: 1,
                  label: ActivityLabel(
                    label: 'Requests',
                    visible: store.homeActivity.requestsUnread(store),
                  ),
                ),
                ButtonSegment(value: 2, label: Text('Delete posts')),
              ],
              selected: {_tab},
              onSelectionChanged: (value) {
                setState(() => _tab = value.first);
                if (_tab == 1) store.markRequestsRead();
              },
            ),
            const SizedBox(height: 20),
            if (_tab == 0) ...[
              TextField(
                decoration: const InputDecoration(labelText: 'Search friends'),
                onChanged: (value) =>
                    setState(() => _search = value.toLowerCase()),
              ),
              for (final id in store.friends.where(
                (id) =>
                    !store.safety.hides(id) &&
                    store.person(id).name.toLowerCase().contains(_search),
              ))
                ListTile(
                  title: Text(store.person(id).name),
                  leading: ProfileAvatar(person: store.person(id)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openProfile(context, store, id),
                ),
              if (store.friends.isEmpty) const EmptyState('No friends yet.'),
              const Divider(),
              OutlinedButton.icon(
                onPressed: () =>
                    pushScreen(context, (_) => FindPeopleScreen(store: store)),
                icon: const Icon(Icons.person_add_alt),
                label: Text('Find people'),
              ),
            ] else if (_tab == 1) ...[
              ActivityLabel(
                label: 'Friend requests',
                visible: store.homeActivity.friendRequestsUnread(store),
              ),
              if (store.incomingFriends.isEmpty)
                const EmptyState('No friend requests.'),
              for (final id in store.incomingFriends.where(
                (id) => !store.safety.hides(id),
              ))
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PersonButton(
                          person: store.person(id),
                          onTap: () => openProfile(context, store, id),
                        ),
                        _requestActions(
                          'Accept friend',
                          (accept) => store.answerFriend(id, accept),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              ActivityLabel(
                label: 'Circle invitations',
                visible: store.homeActivity.circleRequestsUnread(store),
              ),
              if (store.invites.isEmpty)
                const EmptyState('No circle invitations.'),
              for (final invitation in store.invites.where(
                (i) => !store.safety.hides(i.fromId),
              ))
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          store.circle(invitation.circleId).name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'Invited by ${store.person(invitation.fromId).name}',
                        ),
                        const SizedBox(height: 10),
                        _requestActions(
                          'Accept invitation',
                          (accept) => store.answerInvite(invitation, accept),
                        ),
                      ],
                    ),
                  ),
                ),
              if (store.outgoingFriends.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text('Sent friend requests'),
                for (final id in store.outgoingFriends.where(
                  (id) => !store.safety.hides(id),
                ))
                  ListTile(
                    leading: ProfileAvatar(person: store.person(id)),
                    title: Text(store.person(id).name),
                    subtitle: const Text('Awaiting a response.'),
                  ),
              ],
            ] else ...[
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('Posts')),
                  ButtonSegment(value: 1, label: Text('Comments')),
                ],
                selected: {_deleteTab},
                onSelectionChanged: (value) =>
                    setState(() => _deleteTab = value.first),
              ),
              const SizedBox(height: 16),
              if (_deleteTab == 1)
                OwnCommentsList(store: store)
              else ...[
                const Text('Keep this page open until deletion finishes.'),
                if (ownPosts.any((post) => post.deleting)) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'An unfinished deletion is locked. Press Delete again to finish it.',
                  ),
                ],
                const SizedBox(height: 12),
                if (store.loading)
                  const Center(child: CircularProgressIndicator())
                else if (ownPosts.isEmpty)
                  const EmptyState('No goals or prayers to delete.'),
                for (final post in ownPosts)
                  ListTile(
                    key: ValueKey('delete-post-${post.id}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      post.moderated ? 'Removed by moderation' : post.title,
                    ),
                    trailing: _deletingId == post.id && store.saving
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : OutlinedButton(
                            onPressed:
                                _deletingId != null ||
                                    store.saving ||
                                    store.loading
                                ? null
                                : () => _deletePost(post),
                            child: const Text('Delete'),
                          ),
                  ),
              ],
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 12),
              BlockedMembersList(store: store),
            ],
          ],
        ),
      );
    },
  );
}

class OwnCommentsList extends StatefulWidget {
  const OwnCommentsList({super.key, required this.store});
  final AppStore store;
  @override
  State<OwnCommentsList> createState() => _OwnCommentsListState();
}

class _OwnCommentsListState extends State<OwnCommentsList> {
  late final OwnCommentPage _page = widget.store.openOwnComments();
  bool _deleting = false;

  Future<void> _delete(OwnComment item) async {
    if (_deleting || widget.store.saving) return;
    setState(() => _deleting = true);
    try {
      final confirmed = await confirmAction(
        context,
        'Delete comment?',
        'This permanently deletes your comment.',
        confirmLabel: 'Delete',
      );
      if (!confirmed || !mounted) return;
      final saved = await saveAction(
        context,
        widget.store,
        () => widget.store.deleteComment(item.postId, item.comment),
      );
      if (saved && mounted) {
        _page.remove(item);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Comment deleted.')));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _page,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Your comments on goals and prayers',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (_page.loading) const LinearProgressIndicator(),
        if (_page.error != null) Text(_page.error!),
        if (!_page.loading && _page.error == null && _page.comments.isEmpty)
          const EmptyState('No comments on this page.'),
        for (final item in _page.comments)
          ListTile(
            key: ValueKey('delete-comment-${item.postId}-${item.comment.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              item.comment.moderated
                  ? 'Removed by moderation'
                  : item.comment.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(dateLabel(item.comment.createdAt)),
            trailing: OutlinedButton(
              onPressed: _deleting || widget.store.saving || _page.loading
                  ? null
                  : () => _delete(item),
              child: const Text('Delete'),
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: _page.loading || _deleting ? null : () => _page.load(),
              child: const Text('Refresh comments'),
            ),
            if (_page.hasMore)
              TextButton(
                onPressed: _page.loading || _deleting
                    ? null
                    : () => _page.load(next: true),
                child: const Text('Next comments'),
              ),
          ],
        ),
      ],
    ),
  );
}

class FindPeopleScreen extends StatefulWidget {
  const FindPeopleScreen({super.key, required this.store});
  final AppStore store;
  @override
  State<FindPeopleScreen> createState() => _FindPeopleScreenState();
}

class _FindPeopleScreenState extends State<FindPeopleScreen> {
  String _search = '';
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Find people')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Search the currently loaded community profiles.'),
          const SizedBox(height: 16),
          TextField(
            decoration: const InputDecoration(labelText: 'Search by name'),
            onChanged: (value) => setState(() => _search = value.toLowerCase()),
          ),
          for (final person in widget.store.people.values.where(
            (person) =>
                person.id != widget.store.currentUserId &&
                !widget.store.safety.hides(person.id) &&
                person.name.toLowerCase().contains(_search),
          ))
            ListTile(
              leading: ProfileAvatar(person: person),
              title: Text(person.name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openProfile(context, widget.store, person.id),
            ),
        ],
      ),
    ),
  );
}
