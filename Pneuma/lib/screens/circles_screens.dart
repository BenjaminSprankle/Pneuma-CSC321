// Circle discovery, invitations, access controls, and shared chat screens.
import 'package:flutter/material.dart';

import '../widgets/screen_actions.dart';

import 'package:flutter/services.dart';

import '../models/community_safety.dart';
import 'community_screens.dart';
import '../models/app_store.dart';
import '../widgets/notification_dot.dart';
import '../widgets/circle_mention_picker.dart';
import '../widgets/mention_text.dart';
import '../widgets/post_card.dart';
import '../widgets/profile_avatar.dart';
import 'account_screens.dart';
import 'post_screens.dart';

class CirclesPage extends StatefulWidget {
  const CirclesPage({super.key, required this.store});
  final AppStore store;
  @override
  State<CirclesPage> createState() => _CirclesPageState();
}

class _CirclesPageState extends State<CirclesPage> {
  int _tab = 0;
  String _search = '';
  @override
  Widget build(BuildContext context) {
    final groups = widget.store.circles
        .where(
          (group) =>
              (_tab == 0
                  ? group.members.contains(widget.store.currentUserId)
                  : group.isPublic) &&
              group.name.toLowerCase().contains(_search),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 12,
          children: [
            Text('Circles', style: Theme.of(context).textTheme.headlineMedium),
            OutlinedButton.icon(
              onPressed: () => pushScreen(
                context,
                (_) => CreateCircleScreen(store: widget.store),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Create circle'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: Text('My circles')),
            ButtonSegment(value: 1, label: Text('All circles')),
          ],
          selected: {_tab},
          onSelectionChanged: (value) => setState(() => _tab = value.first),
        ),
        const SizedBox(height: 16),
        TextField(
          decoration: InputDecoration(
            labelText: _tab == 0
                ? 'Search my circles'
                : 'Search public circles',
          ),
          onChanged: (value) => setState(() => _search = value.toLowerCase()),
        ),
        const SizedBox(height: 16),
        if (groups.isEmpty) const EmptyState('No circles found.'),
        for (final group in groups)
          Card(
            child: ListTile(
              title: ActivityLabel(
                label: group.name,
                mention: widget.store.homeActivity.circleMentionUnread(
                  widget.store,
                  group,
                ),
                visible: widget.store.homeActivity.circleUnread(
                  widget.store,
                  group,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => pushScreen(
                context,
                (_) => CircleScreen(store: widget.store, group: group),
              ),
            ),
          ),
      ],
    );
  }
}

class CreateCircleScreen extends StatefulWidget {
  const CreateCircleScreen({super.key, required this.store});
  final AppStore store;
  @override
  State<CreateCircleScreen> createState() => _CreateCircleScreenState();
}

class _CreateCircleScreenState extends State<CreateCircleScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _public = false;
  bool _all = true;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create circle')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Form(
          key: _form,
          child: TextFormField(
            controller: _name,
            maxLength: 50,
            decoration: const InputDecoration(labelText: 'Circle name'),
            validator: (value) =>
                value == null || value.trim().isEmpty ? 'Add a name.' : null,
          ),
        ),
        SwitchListTile(
          title: const Text('Public circle'),
          subtitle: const Text(
            'Anyone can find and join public circles. Private circles require an invitation.',
          ),
          value: _public,
          onChanged: (value) => setState(() => _public = value),
        ),
        SwitchListTile(
          title: const Text('All members can write'),
          subtitle: const Text(
            'Otherwise only you and selected members can message, comment, or add goals and prayers. Everyone else can view.',
          ),
          value: _all,
          onChanged: (value) => setState(() => _all = value),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () async {
            if (!_form.currentState!.validate() || widget.store.saving) return;
            final problem = contentError(_name.text);
            if (!widget.store.safety.canPost || problem != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    problem ??
                        'Posting access is unavailable. See Community safety.',
                  ),
                ),
              );
              return;
            }
            final group = widget.store.createCircle(_name.text, _public, _all);
            if (!await widget.store.flush() || !context.mounted) return;
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => CircleScreen(store: widget.store, group: group),
              ),
            );
          },
          child: const Text('Create circle'),
        ),
      ],
    ),
  );
}

class CircleScreen extends StatefulWidget {
  const CircleScreen({super.key, required this.store, required this.group});
  final AppStore store;
  final Circle group;
  @override
  State<CircleScreen> createState() => _CircleScreenState();
}

class _CircleScreenState extends State<CircleScreen> {
  final _message = TextEditingController();
  final _mentionDraft = MentionDraft();
  final _chatScroll = ScrollController();
  final _messageFocus = FocusNode();
  String? _replyToId;
  bool _viewingHistory = false;
  bool _jumping = false;
  String? _highlightedMessage;
  int _tab = 0;
  bool _leaving = false;
  bool _pinning = false;
  bool _pinExpanded = false;
  String? _shownPinId;
  final Map<String, GlobalKey> _messageKeys = {};
  final Set<String> _messageDetails = {};

  @override
  void initState() {
    super.initState();
    _message.addListener(_composerChanged);
    _messageFocus.addListener(_composerChanged);
    widget.store.addListener(_readActivity);
    _readActivity();
  }

  void _composerChanged() {
    _mentionDraft.update(_message.text);
    if (mounted) setState(() {});
  }

  void _selectMention(MentionQuery query, Person person) {
    final store = widget.store;
    if (!widget.group.members.contains(person.id) ||
        store.safety.hides(person.id)) {
      return;
    }
    if (_message.text.length -
            (query.end - query.start) +
            person.name.length +
            2 >
        5000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This mention would exceed the message limit.'),
        ),
      );
      return;
    }
    final caret = _mentionDraft.select(query, person.id, person.name);
    _message.value = TextEditingValue(
      text: _mentionDraft.text,
      selection: TextSelection.collapsed(offset: caret),
    );
    _messageFocus.requestFocus();
    setState(() {});
  }

  void _submitMessage() {
    final query = _message.selection.isCollapsed
        ? _mentionDraft.queryAt(_message.selection.baseOffset)
        : null;
    if (query != null && _mentionDraft.mentions.length < maxMessageMentions) {
      final store = widget.store;
      final ids = store.mentionableMembers(widget.group).toList();
      if (ids.any((id) => !store.people.containsKey(id))) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Choose a Circle member when the list finishes loading.',
            ),
          ),
        );
        _messageFocus.requestFocus();
        return;
      }
      final exact = ids
          .map((id) => store.people[id]!)
          .where(
            (p) => p.name.toLowerCase() == query.query.trim().toLowerCase(),
          )
          .toList();
      if (exact.length == 1) {
        _selectMention(query, exact.single);
        return;
      }
      if (exact.length > 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'More than one member has that name. Choose the person from the list.',
            ),
          ),
        );
        _messageFocus.requestFocus();
        return;
      }
    }
    _send();
  }

  void _readActivity() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final store = widget.store;
      final at = store.homeActivity.circleActivityAt(store, widget.group);
      if (at != null &&
          store.homeActivity.unread('circle-${widget.group.id}', at)) {
        store.markActivityRead('circle-${widget.group.id}', at);
      }
    });
  }

  Future<void> _leave() async {
    if (_leaving ||
        widget.store.saving ||
        widget.group.adminId == widget.store.currentUserId) {
      return;
    }
    setState(() => _leaving = true);
    try {
      final confirmed = await confirmAction(
        context,
        'Are you sure?',
        'Leave ${widget.group.name}? Your posts and messages will stay in the group. You can rejoin a public group or accept a new invitation.',
        confirmLabel: 'Leave group',
      );
      if (!confirmed || !mounted) return;
      final saved = await saveAction(
        context,
        widget.store,
        () => widget.store.leaveCircle(widget.group),
      );
      if (saved && mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _leaving = false);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_readActivity);
    _message.removeListener(_composerChanged);
    _messageFocus.removeListener(_composerChanged);
    _message.dispose();
    _chatScroll.dispose();
    _messageFocus.dispose();
    widget.store.closeMessageContext(widget.group);
    super.dispose();
  }

  // Scroll to the latest message after the store updates the chat.
  Future<void> _send() async {
    if (!widget.store.safety.canPost ||
        widget.store.saving ||
        !widget.group.canWrite(widget.store.currentUserId) ||
        _message.text.trim().isEmpty) {
      return;
    }
    final saved = await saveAction(
      context,
      widget.store,
      () => widget.store.sendMessage(
        widget.group,
        _message.text,
        replyToId: _replyToId,
        mentions: List.of(_mentionDraft.mentions),
      ),
    );
    if (!saved || !mounted) return;
    _message.clear();
    setState(() {
      _replyToId = null;
      _viewingHistory = false;
    });
    widget.store.closeMessageContext(widget.group);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScroll.hasClients) {
        _chatScroll.animateTo(
          _chatScroll.position.minScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final group = widget.group;
      final store = widget.store;
      final member = group.members.contains(widget.store.currentUserId);
      return Scaffold(
        appBar: AppBar(
          title: Text(group.name),
          actions: [
            // Circle owners manage invitations and the single writing permission here.
            if (member)
              PopupMenuButton<String>(
                enabled: !_leaving && !store.saving,
                onSelected: (action) {
                  if (action == 'leave') {
                    _leave();
                  } else {
                    pushScreen(
                      context,
                      (_) => action == 'invite'
                          ? InvitePeopleScreen(store: store, group: group)
                          : ManageMembersScreen(store: store, group: group),
                    );
                  }
                },
                itemBuilder: (_) => [
                  if (group.adminId == store.currentUserId)
                    const PopupMenuItem(
                      value: 'invite',
                      child: Text('Add people'),
                    ),
                  if (group.adminId == store.currentUserId)
                    const PopupMenuItem(
                      value: 'members',
                      child: Text('Manage members'),
                    ),
                  PopupMenuItem(
                    value: 'leave',
                    enabled: group.adminId != store.currentUserId,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Leave group'),
                        if (group.adminId == store.currentUserId)
                          const Text(
                            'Creator must remain admin',
                            style: TextStyle(fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: !member
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('You are not a member of this group.'),
                      const SizedBox(height: 16),
                      if (group.isPublic)
                        FilledButton(
                          onPressed: () => store.join(group),
                          child: const Text('Join circle'),
                        )
                      else
                        const Text('Accept an invitation in Requests to join.'),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(
                          '${group.isPublic ? 'Public' : 'Private'} · ${group.members.length} members · '
                          '${store.person(group.adminId).name} is admin',
                        ),
                        SegmentedButton<int>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 0, label: Text('Chat')),
                            ButtonSegment(value: 1, label: Text('Goals')),
                            ButtonSegment(value: 2, label: Text('Prayers')),
                          ],
                          selected: {_tab},
                          onSelectionChanged: (value) =>
                              setState(() => _tab = value.first),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _tab == 0
                        ? _chat(store, group)
                        : _posts(store, group),
                  ),
                ],
              ),
      );
    },
  );
  Future<void> _changePin(String? id, {String? expectedVersion}) async {
    if (_pinning || widget.store.saving) return;
    setState(() => _pinning = true);
    CirclePinChange? change;
    try {
      final saved = await saveAction(context, widget.store, () {
        change = widget.store.pinMessage(
          widget.group,
          id,
          expectedVersion: expectedVersion,
        );
      });
      if (!mounted || !saved || change == null) return;
      final receipt = change!;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            id == null
                ? 'Message unpinned.'
                : receipt.previousMessageId == null
                ? 'Message pinned.'
                : 'Pinned message replaced.',
          ),
          action: expectedVersion == null
              ? SnackBarAction(
                  label: 'Undo',
                  onPressed: () => _changePin(
                    receipt.previousMessageId,
                    expectedVersion: receipt.version,
                  ),
                )
              : null,
        ),
      );
    } finally {
      if (mounted) setState(() => _pinning = false);
    }
  }

  void _viewPin(AppStore store, Circle group, Comment message) {
    final target = _messageKeys[message.id]?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        alignment: 0.5,
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.65,
          child: AnimatedBuilder(
            animation: store,
            builder: (context, _) {
              final current = store.visiblePin(group);
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: current?.id != message.id
                    ? const Text('This pinned message is no longer available.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pinned message',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            store.person(current!.authorId).name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 8),
                          SelectableText(current.text),
                        ],
                      ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _pinBanner(
    AppStore store,
    Circle group,
    Comment message,
    double availableHeight,
  ) {
    final compact = availableHeight < 320;
    if (_shownPinId != message.id) {
      _shownPinId = message.id;
      _pinExpanded = false;
    }
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('circle-pin-banner'),
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, compact ? 4 : 8, 8, compact ? 4 : 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.push_pin, size: 16, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pinned · ${store.person(message.authorId).name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              IconButton(
                tooltip: compact
                    ? 'View message'
                    : _pinExpanded
                    ? 'Collapse pinned message'
                    : 'Expand pinned message',
                onPressed: compact
                    ? () => _viewPin(store, group, message)
                    : () => setState(() => _pinExpanded = !_pinExpanded),
                icon: Icon(
                  compact
                      ? Icons.open_in_full
                      : _pinExpanded
                      ? Icons.expand_less
                      : Icons.expand_more,
                ),
                visualDensity: VisualDensity.compact,
              ),
              if (group.adminId == store.currentUserId)
                IconButton(
                  tooltip: 'Unpin message',
                  onPressed: _pinning || store.saving
                      ? null
                      : () => _changePin(null),
                  icon: const Icon(Icons.close, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          if (!compact) ...[
            if (_pinExpanded)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: availableHeight * 0.25),
                child: SingleChildScrollView(
                  child: SelectableText(message.text),
                ),
              )
            else
              InkWell(
                onTap: () => setState(() => _pinExpanded = true),
                child: Text(
                  message.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            TextButton(
              onPressed: () => _viewPin(store, group, message),
              child: const Text('View message'),
            ),
          ],
        ],
      ),
    );
  }

  void _reply(Comment message) {
    final store = widget.store;
    if (!store.safety.canPost ||
        store.saving ||
        !widget.group.canWrite(store.currentUserId)) {
      return;
    }
    setState(() => _replyToId = message.id);
    _messageFocus.requestFocus();
  }

  Future<void> _jumpToReply(Comment target) async {
    if (_jumping) return;
    setState(() => _jumping = true);
    try {
      final store = widget.store;
      final group = widget.group;
      final current = _viewingHistory
          ? group.messageContext
          : store.visibleMessages(group);
      if (!current.any((m) => m.id == target.id)) {
        await store.loadMessageContext(group, target);
        if (!mounted || !group.members.contains(store.currentUserId)) return;
        setState(() => _viewingHistory = true);
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_chatScroll.hasClients) return;
      // Variable-height bubbles are lazy: walk the bounded window until built.
      _chatScroll.jumpTo(_chatScroll.position.maxScrollExtent);
      await WidgetsBinding.instance.endOfFrame;
      while (mounted && _chatScroll.hasClients) {
        final targetContext = _messageKeys[target.id]?.currentContext;
        if (targetContext != null && targetContext.mounted) {
          await Scrollable.ensureVisible(
            targetContext,
            alignment: 0.5,
            duration: const Duration(milliseconds: 250),
          );
          if (mounted) setState(() => _highlightedMessage = target.id);
          return;
        }
        if (_chatScroll.offset <= _chatScroll.position.minScrollExtent) break;
        _chatScroll.jumpTo(
          (_chatScroll.offset - _chatScroll.position.viewportDimension * 0.7)
              .clamp(
                _chatScroll.position.minScrollExtent,
                _chatScroll.position.maxScrollExtent,
              ),
        );
        await WidgetsBinding.instance.endOfFrame;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That message is no longer available.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to load that message. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _jumping = false);
    }
  }

  Widget _replyLabel(
    AppStore store,
    Circle group,
    String id, {
    bool composer = false,
    bool own = false,
  }) {
    final target = store.replyTarget(group, id);
    final button = TextButton(
      key: ValueKey(
        composer ? 'reply-composer-preview' : 'reply-reference-$id',
      ),
      style: TextButton.styleFrom(
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        alignment: !composer && own
            ? Alignment.centerRight
            : Alignment.centerLeft,
        padding: EdgeInsets.symmetric(
          horizontal: composer ? 8 : 0,
          vertical: 4,
        ),
      ),
      onPressed: target == null || _jumping ? null : () => _jumpToReply(target),
      child: Text(
        target == null
            ? 'Original message unavailable'
            : 'Responding to ${target.text.replaceAll(RegExp(r"[\r\n]+"), " ")}',
        softWrap: true,
        textAlign: !composer && own ? TextAlign.end : TextAlign.start,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: composer
              ? null
              : (Theme.of(context).textTheme.bodySmall?.fontSize ?? 13) / 2,
        ),
      ),
    );
    if (!composer) return button;
    return Row(
      children: [
        Expanded(child: button),
        IconButton(
          tooltip: 'Cancel reply',
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => setState(() => _replyToId = null),
        ),
      ],
    );
  }

  Widget _chat(AppStore store, Circle group) {
    final pin = store.visiblePin(group);
    final messages = _viewingHistory
        ? store.visibleComments(group.messageContext)
        : store.visibleMessages(group);
    if (!group.canWrite(store.currentUserId) || !store.safety.canPost) {
      _replyToId = null;
    }
    _messageKeys.removeWhere((id, _) => !messages.any((m) => m.id == id));
    final query =
        _messageFocus.hasFocus &&
            _message.selection.isCollapsed &&
            store.safety.canPost &&
            group.canWrite(store.currentUserId) &&
            _mentionDraft.mentions.length < maxMessageMentions
        ? _mentionDraft.queryAt(_message.selection.baseOffset)
        : null;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          if (pin != null) _pinBanner(store, group, pin, constraints.maxHeight),
          if (_viewingHistory)
            TextButton.icon(
              icon: const Icon(Icons.arrow_downward),
              label: const Text('Earlier conversation · Back to latest'),
              onPressed: () {
                setState(() {
                  _viewingHistory = false;
                  _highlightedMessage = null;
                });
                store.closeMessageContext(group);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _chatScroll.hasClients) {
                    _chatScroll.jumpTo(_chatScroll.position.minScrollExtent);
                  }
                });
              },
            ),
          Expanded(
            child: ListView(
              controller: _chatScroll,
              reverse: true,
              padding: const EdgeInsets.all(16),
              children: [
                if (store.visibleMessages(group).isEmpty)
                  EmptyState(
                    (store.safety.canPost &&
                            group.canWrite(store.currentUserId))
                        ? 'Start the conversation.'
                        : 'No messages yet.',
                  ),
                for (var i = messages.length - 1; i >= 0; i--)
                  KeyedSubtree(
                    key: _messageKeys.putIfAbsent(
                      messages[i].id,
                      () => GlobalKey(),
                    ),
                    child: Column(
                      children: [
                        if (i == 0 ||
                            _startsTimeSection(messages[i - 1], messages[i]))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              '${MaterialLocalizations.of(context).formatMediumDate(messages[i].createdAt.toLocal())} · ${TimeOfDay.fromDateTime(messages[i].createdAt.toLocal()).format(context)}',
                              key: ValueKey('message-time-${messages[i].id}'),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ),
                        _messageBubble(
                          store,
                          group,
                          messages[i],
                          startsRun:
                              i == 0 ||
                              messages[i - 1].authorId != messages[i].authorId,
                        ),
                      ],
                    ),
                  ),
                // The list is reversed, so its last child is above the chat.
                if (!_viewingHistory && group.messageHistory != null) ...[
                  if (group.messageHistory!.error != null)
                    Text(
                      group.messageHistory!.error!,
                      textAlign: TextAlign.center,
                    ),
                  if (group.messageHistory!.hasMore)
                    TextButton.icon(
                      icon: const Icon(Icons.expand_less),
                      label: Text(
                        group.messageHistory!.loading
                            ? 'Loading…'
                            : 'Load more',
                      ),
                      onPressed: group.messageHistory!.loading
                          ? null
                          : () => store.loadOlderMessages(group),
                    ),
                ],
              ],
            ),
          ),
          if (!(store.safety.canPost && group.canWrite(store.currentUserId)))
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'View only · Only circle writers can message, comment, or add goals and prayers.',
              ),
            ),
          if (query != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * 0.3 > 160
                      ? 160
                      : constraints.maxHeight * 0.3,
                ),
                child: CircleMentionPicker(
                  store: store,
                  circle: group,
                  query: query.query,
                  onSelect: (person) => _selectMention(query, person),
                ),
              ),
            ),
          if (_replyToId != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _replyLabel(store, group, _replyToId!, composer: true),
            ),
          _composer(store, group, query, constraints.maxHeight),
        ],
      ),
    );
  }

  Widget _composer(
    AppStore store,
    Circle group,
    MentionQuery? query,
    double availableHeight,
  ) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: availableHeight < 200 ? 0 : 12,
      ),
      child: Row(
        children: [
          Expanded(
            child: CallbackShortcuts(
              bindings:
                  query != null &&
                      store
                          .mentionableMembers(group)
                          .any(
                            (id) =>
                                store.people[id]?.name.toLowerCase() ==
                                query.query.trim().toLowerCase(),
                          )
                  ? {
                      const SingleActivator(LogicalKeyboardKey.enter):
                          _submitMessage,
                    }
                  : const {},
              child: TextField(
                enabled:
                    (store.safety.canPost &&
                    group.canWrite(store.currentUserId)),
                controller: _message,
                focusNode: _messageFocus,
                maxLength: 5000,
                minLines: 1,
                maxLines: availableHeight < 200 ? 1 : 4,
                decoration: InputDecoration(
                  hintText: 'Message',
                  helperText: _mentionDraft.mentions.isNotEmpty
                      ? 'Mentioning ${_mentionDraft.mentions.map((m) => store.person(m.userId).name).toSet().join(', ')}${_mentionDraft.mentions.length >= maxMessageMentions ? ' (limit: $maxMessageMentions)' : ''}'
                      : query != null
                      ? 'Choose a person from the list to notify them.'
                      : null,
                  helperMaxLines: 2,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onSubmitted: (_) => _submitMessage(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Send message',
            onPressed:
                (store.safety.canPost &&
                    group.canWrite(store.currentUserId) &&
                    !store.saving)
                ? _send
                : null,
            icon: const Icon(Icons.send),
          ),
        ],
      ),
    ),
  );

  bool _startsTimeSection(Comment previous, Comment current) {
    final before = previous.createdAt.toLocal();
    final after = current.createdAt.toLocal();
    return !DateUtils.isSameDay(before, after) ||
        after.difference(before) >= const Duration(minutes: 30);
  }

  Widget _messageBubble(
    AppStore store,
    Circle group,
    Comment message, {
    required bool startsRun,
  }) {
    final own = message.authorId == store.currentUserId;
    final colors = Theme.of(context).colorScheme;
    final foreground = own ? colors.onPrimaryContainer : colors.onSurface;
    final person = store.person(message.authorId);
    return Align(
      alignment: own ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: 0.82,
        child: Align(
          alignment: own ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: own
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                if (startsRun)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 36, bottom: 4),
                    child: Text(
                      person.name,
                      key: ValueKey('message-name-${message.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (message.replyToId != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 50, right: 14),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: _replyLabel(
                        store,
                        group,
                        message.replyToId!,
                        own: own,
                      ),
                    ),
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      button: true,
                      label: 'Open ${person.name} profile',
                      child: GestureDetector(
                        onTap: () =>
                            openProfile(context, store, message.authorId),
                        behavior: HitTestBehavior.opaque,
                        child: ProfileAvatar(
                          key: ValueKey('message-avatar-${message.id}'),
                          person: person,
                          radius: 14,
                          transparent: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: own
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onDoubleTap: () => _reply(message),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() {
                              if (!_messageDetails.add(message.id)) {
                                _messageDetails.remove(message.id);
                              }
                            }),
                            child: Container(
                              key: ValueKey('message-${message.id}'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              constraints: const BoxConstraints(maxWidth: 560),
                              decoration: BoxDecoration(
                                border: _highlightedMessage == message.id
                                    ? Border.all(
                                        color: colors.primary,
                                        width: 2,
                                      )
                                    : null,
                                color: own
                                    ? colors.primaryContainer
                                    : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(20),
                                  topRight: const Radius.circular(20),
                                  bottomLeft: Radius.circular(own ? 20 : 4),
                                  bottomRight: Radius.circular(own ? 4 : 20),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MentionText(
                                    text: message.text,
                                    mentions: message.mentions,
                                    onOpen: (id) {
                                      if (!store.safety.hides(id)) {
                                        openProfile(context, store, id);
                                      }
                                    },
                                    style: TextStyle(color: foreground),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_messageDetails.contains(message.id))
                            _messageDetailsRow(store, group, message, own),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _messageDetailsRow(
    AppStore store,
    Circle group,
    Comment message,
    bool own,
  ) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Wrap(
        key: ValueKey('message-details-${message.id}'),
        alignment: own ? WrapAlignment.end : WrapAlignment.start,
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${dateLabel(message.createdAt)} ${TimeOfDay.fromDateTime(message.createdAt).format(context)}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          ReportContentButton(
            store: store,
            target: ReportTarget(
              ReportKind.message,
              message.id,
              parentId: group.id,
            ),
          ),
          if (group.adminId == store.currentUserId)
            PopupMenuButton<String>(
              key: ValueKey('pin-options-${message.id}'),
              tooltip: 'Message options',
              enabled: !_pinning && !store.saving,
              icon: const Icon(Icons.more_horiz, size: 20),
              onSelected: (_) => _changePin(
                group.pinnedMessageId == message.id ? null : message.id,
              ),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'pin',
                  enabled:
                      group.pinnedMessageId == message.id ||
                      store.safety.canPost,
                  child: Text(
                    group.pinnedMessageId == message.id
                        ? 'Unpin message'
                        : 'Pin message',
                  ),
                ),
              ],
            ),
        ],
      ),
    ),
  );

  Widget _posts(AppStore store, Circle group) {
    final kind = _tab == 1 ? PostKind.goal : PostKind.prayer;
    final posts = store.circlePosts(group, kind);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (store.safety.canPost && group.canWrite(store.currentUserId))
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: store.saving
                  ? null
                  : () => pushScreen(
                      context,
                      (_) => CreatePostScreen(
                        store: store,
                        kind: kind,
                        circle: group,
                      ),
                    ),
              icon: const Icon(Icons.add),
              label: Text(
                kind == PostKind.goal ? 'Create goal' : 'Create prayer',
              ),
            ),
          )
        else
          const Text(
            'View only · Writing privileges are required to message, comment, or add goals and prayers.',
          ),
        const SizedBox(height: 16),
        if (posts.isEmpty) const EmptyState('No shared items yet.'),
        for (final post in posts)
          PostCard(
            store: store,
            post: post,
            onOpen: () => openPost(context, store, post, circle: group),
            onProfile: (id) => openProfile(context, store, id),
          ),
      ],
    );
  }
}

// Manage members provides access and kick controls.
class ManageMembersScreen extends StatelessWidget {
  const ManageMembersScreen({
    super.key,
    required this.store,
    required this.group,
  });
  final AppStore store;
  final Circle group;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Manage members')),
      body: group.adminId != store.currentUserId
          ? const Center(
              child: Text('Only the circle admin can manage members.'),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [_MemberControls(store: store, group: group)],
            ),
    ),
  );
}

class _MemberControls extends StatefulWidget {
  const _MemberControls({required this.store, required this.group});
  final AppStore store;
  final Circle group;
  @override
  State<_MemberControls> createState() => _MemberControlsState();
}

class _MemberControlsState extends State<_MemberControls> {
  String? _kickingId;

  Future<void> _kick(String id) async {
    if (_kickingId != null || widget.store.saving) return;
    setState(() => _kickingId = id);
    try {
      final confirmed = await confirmAction(
        context,
        'Are you sure?',
        'Kick ${widget.store.person(id).name} from ${widget.group.name}? Their posts and messages will stay. They can rejoin a public group or accept a new invitation.',
        confirmLabel: 'Kick',
      );
      if (!confirmed || !mounted) return;
      final saved = await saveAction(
        context,
        widget.store,
        () => widget.store.kickMember(widget.group, id),
      );
      if (saved && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Member removed.')));
      }
    } finally {
      if (mounted) setState(() => _kickingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final group = widget.group;
    if (group.adminId != store.currentUserId) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Members', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text(
          'Full access: chat, comments, goals, and prayers. Restricted: view only.',
        ),
        const SizedBox(height: 12),
        for (final id in group.members)
          Card(
            key: ValueKey('member-$id'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    store.person(id).name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (id == group.adminId)
                    const Text('Admin · Full access')
                  else
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<bool>(
                            key: ValueKey('$id-${group.canWrite(id)}'),
                            initialValue: group.canWrite(id),
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Access',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: true,
                                child: Text('Full access'),
                              ),
                              DropdownMenuItem(
                                value: false,
                                child: Text('Restricted'),
                              ),
                            ],
                            onChanged: store.saving || _kickingId != null
                                ? null
                                : (value) async {
                                    if (value == null) return;
                                    await saveAction(
                                      context,
                                      store,
                                      () => store.setMemberAccess(
                                        group,
                                        id,
                                        value,
                                      ),
                                    );
                                  },
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: store.saving || _kickingId != null
                              ? null
                              : () => _kick(id),
                          child: Text(
                            _kickingId == id && store.saving
                                ? 'Removing…'
                                : 'Kick',
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class InvitePeopleScreen extends StatefulWidget {
  const InvitePeopleScreen({
    super.key,
    required this.store,
    required this.group,
  });
  final AppStore store;
  final Circle group;
  @override
  State<InvitePeopleScreen> createState() => _InvitePeopleScreenState();
}

class _InvitePeopleScreenState extends State<InvitePeopleScreen> {
  String _search = '';
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Add people')),
      body: widget.group.adminId != widget.store.currentUserId
          ? const Center(child: Text('Only the circle admin can add people.'))
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('Invite friends to join this circle.'),
                const SizedBox(height: 16),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search friends',
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.toLowerCase()),
                ),
                for (final id in widget.store.friends.where(
                  (id) => widget.store
                      .person(id)
                      .name
                      .toLowerCase()
                      .contains(_search),
                ))
                  ListTile(
                    title: Text(widget.store.person(id).name),
                    trailing: TextButton(
                      onPressed:
                          widget.store.saving ||
                              widget.group.members.contains(id) ||
                              widget.store.sentCircleInvites[widget.group.id]
                                      ?.contains(id) ==
                                  true
                          ? null
                          : () => widget.store.invite(widget.group, id),
                      child: Text(
                        widget.group.members.contains(id)
                            ? 'Member'
                            : widget.store.sentCircleInvites[widget.group.id]
                                      ?.contains(id) ==
                                  true
                            ? 'Invited'
                            : 'Invite',
                      ),
                    ),
                  ),
                if (widget.store.friends.isEmpty)
                  const EmptyState('Add friends before inviting people.'),
              ],
            ),
    ),
  );
}
