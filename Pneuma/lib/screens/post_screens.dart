// Goals, prayers, and sharing use the live store; tests inject isolated fixtures.
import 'package:flutter/material.dart';

import '../widgets/screen_actions.dart';
export '../widgets/screen_actions.dart' show saveAction, confirmAction;

import '../models/community_safety.dart';
import 'community_screens.dart';
import '../models/app_store.dart';
import '../models/pacific_calendar.dart';
import '../models/comment_page.dart';
import '../widgets/post_card.dart';
import 'account_screens.dart';
import '../models/feed_search.dart';
import '../widgets/hashtag_field.dart';

// One helper opens the same detail page from Home, Feed, Profiles, or Circles.
void openPost(
  BuildContext context,
  AppStore store,
  Post post, {
  Circle? circle,
}) {
  pushScreen(
    context,
    (_) => PostScreen(store: store, post: post, circle: circle),
  );
}

class CreatePage extends StatelessWidget {
  const CreatePage({super.key, required this.store, required this.onCreated});
  final AppStore store;
  final VoidCallback onCreated;
  // After sharing a new item, return the shell to Home.
  Future<void> _create(BuildContext context, PostKind kind) async {
    final saved = await pushScreen<bool>(
      context,
      (_) => CreatePostScreen(store: store, kind: kind),
    );
    if (saved == true && context.mounted) onCreated();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Create', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 12),
      const Text('Start with a goal or prayer, then choose who can see it.'),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: () => _create(context, PostKind.goal),
        icon: const Icon(Icons.flag_outlined),
        label: const Text('Create goal'),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: () => _create(context, PostKind.prayer),
        icon: const Icon(Icons.favorite_outline),
        label: const Text('Create prayer request'),
      ),
    ],
  );
}

class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({
    super.key,
    required this.store,
    required this.kind,
    this.circle,
  });
  final AppStore store;
  final PostKind kind;
  final Circle? circle;
  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _details = TextEditingController();
  final _duration = TextEditingController(text: '100');
  final _tags = TextEditingController();
  GoalFrequency _frequency = GoalFrequency.daily;
  bool _temporaryPrayer = false;
  int _prayerDuration = 1;
  PrayerDurationUnit _prayerDurationUnit = PrayerDurationUnit.days;
  bool _adding = false;
  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    _duration.dispose();
    _tags.dispose();
    super.dispose();
  }

  // Add opens destination choices; backing out discards the unpublished draft.
  Future<void> _add() async {
    if (_adding || !_form.currentState!.validate()) return;
    setState(() => _adding = true);
    final problem = contentError(
      '${_title.text} ${_details.text} ${_tags.text}',
    );
    if (!widget.store.safety.canPost || problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            problem ??
                'Your posting access is unavailable. See Community safety.',
          ),
        ),
      );
      setState(() => _adding = false);
      return;
    }
    final post = widget.store.create(
      kind: widget.kind,
      title: _title.text,
      description: _details.text,
      days: (int.tryParse(_duration.text) ?? 100) * _frequency.durationUnitDays,
      frequency: _frequency,
      prayerDuration: widget.kind == PostKind.prayer && _temporaryPrayer
          ? _prayerDuration
          : null,
      prayerDurationUnit: _prayerDurationUnit,
      tags: _tags.text,
    );
    final saved = await pushScreen<bool>(
      context,
      (_) => SharingScreen(
        store: widget.store,
        post: post,
        initialCircle: widget.circle,
      ),
    );
    if (post.draft) widget.store.deletePost(post);
    if (!mounted) return;
    if (saved == true) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _adding = false);
    }
  }

  List<Widget> _goalFields() => [
    DropdownButtonFormField<GoalFrequency>(
      initialValue: _frequency,
      decoration: const InputDecoration(labelText: 'Frequency'),
      items: [
        for (final frequency in GoalFrequency.values)
          DropdownMenuItem(value: frequency, child: Text(frequency.label)),
      ],
      onChanged: _adding
          ? null
          : (value) => setState(() => _frequency = value!),
    ),
    const SizedBox(height: 8),
    Text(
      'Check in after each ${_frequency.intervalDays == 1 ? 'day' : '${_frequency.intervalDays} days'}. '
      'Answer anytime on the scheduled day, midnight to midnight Pacific time. '
      '${_frequency == GoalFrequency.monthly ? 'Each month is 30 days. ' : ''}'
      'A shorter final period ends with your time frame.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 16),
    TextFormField(
      controller: _duration,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: 'Time frame (${_frequency.durationUnit})',
      ),
      validator: (value) {
        final amount = int.tryParse(value ?? '') ?? 0;
        final minimum = _frequency.durationUnitDays == 1 ? 2 : 1;
        final maximum = 36500 ~/ _frequency.durationUnitDays;
        return amount < minimum || amount > maximum
            ? 'Choose $minimum–$maximum ${_frequency.durationUnit}.'
            : null;
      },
    ),
  ];

  List<Widget> _prayerFields() => [
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Temporary prayer'),
      subtitle: Text(
        _temporaryPrayer
            ? 'Choose how long this prayer lasts.'
            : 'Always · this prayer has no end date.',
      ),
      value: _temporaryPrayer,
      onChanged: _adding
          ? null
          : (value) => setState(() => _temporaryPrayer = value),
    ),
    if (_temporaryPrayer) ...[
      const SizedBox(height: 8),
      SegmentedButton<PrayerDurationUnit>(
        segments: [
          for (final unit in PrayerDurationUnit.values)
            ButtonSegment(value: unit, label: Text(unit.label)),
        ],
        selected: {_prayerDurationUnit},
        onSelectionChanged: _adding
            ? null
            : (value) => setState(() => _prayerDurationUnit = value.first),
      ),
      const SizedBox(height: 12),
      Text(
        'Duration: $_prayerDuration ${_prayerDurationUnit.label.toLowerCase()}${_prayerDuration == 1 ? '' : 's'}',
      ),
      Slider(
        min: 1,
        max: 12,
        divisions: 11,
        value: _prayerDuration.toDouble(),
        label: '$_prayerDuration',
        onChanged: _adding
            ? null
            : (value) => setState(() => _prayerDuration = value.round()),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: const [Text('1'), Text('12')],
      ),
      if (_prayerDurationUnit == PrayerDurationUnit.months)
        Text(
          'Each month is 30 days.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      const SizedBox(height: 8),
      Text(
        'When time runs out, this prayer and its activity are permanently deleted while your app is open or on your next login. Switch off in Update to keep it.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 16),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final goal = widget.kind == PostKind.goal;
    return Scaffold(
      appBar: AppBar(title: Text(goal ? 'New goal' : 'New prayer request')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _title,
                maxLength: 50,
                decoration: InputDecoration(
                  labelText: goal ? 'Goal name' : 'Short title',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Add a title.'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _details,
                maxLength: 20000,
                minLines: 4,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Description / details',
                ),
              ),
              const SizedBox(height: 16),
              ...(goal ? _goalFields() : _prayerFields()),
              const SizedBox(height: 16),
              HashtagField(
                store: widget.store,
                controller: _tags,
                label: '#tags',
                hint: '#family #peace',
                validator: (value) {
                  final tags = parseHashtags(value ?? '');
                  if (tags.length > 20) return 'Use up to 20 tags.';
                  if (tags.any((tag) => !catalogueHashtag(tag))) {
                    return 'Use tags up to 64 characters, without slashes.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _adding ? null : _add,
                child: const Text('Add'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SharingScreen extends StatefulWidget {
  const SharingScreen({
    super.key,
    required this.store,
    required this.post,
    this.initialCircle,
  });
  final AppStore store;
  final Post post;
  final Circle? initialCircle;
  @override
  State<SharingScreen> createState() => _SharingScreenState();
}

class _SharingScreenState extends State<SharingScreen> {
  static const int _maxCircles = 5;

  late bool _publicly = widget.post.isPublic;
  late final Set<String> _circles = _initialCircles();
  String? _saveError;

  Set<String> _initialCircles() {
    final selected = {...widget.post.circleIds};
    final initial = widget.initialCircle;
    if (initial != null &&
        initial.canWrite(widget.store.currentUserId) &&
        selected.length < _maxCircles) {
      selected.add(initial.id);
    }
    return selected;
  }

  bool get _hasValidCircleCount => _circles.length <= _maxCircles;

  String _audienceSummary() {
    final count = _circles.length;
    final circleLabel = count == 1 ? '1 Circle' : '$count Circles';
    if (!_publicly && count == 0) {
      return 'After saving, this post will not appear in the public feed or any Circles.';
    }
    if (!_publicly) {
      return 'After saving, this post will be shared with $circleLabel and will not appear in the public feed.';
    }
    if (count == 0) {
      return 'After saving, this post will appear in the public feed and will not be attached to any Circles.';
    }
    return 'After saving, this post will appear in the public feed and be shared with $circleLabel.';
  }

  String? _lockedSelectionNotice({
    required int unavailableCount,
    required int readOnlyCount,
  }) {
    final totalLocked = unavailableCount + readOnlyCount;
    if (totalLocked == 0) return null;
    final details = <String>[
      if (unavailableCount > 0) '$unavailableCount unavailable',
      if (readOnlyCount > 0) '$readOnlyCount read-only',
    ];
    final noun = totalLocked == 1 ? 'selected Circle' : 'selected Circles';
    return '$totalLocked $noun (${details.join(', ')}) cannot be changed here. Existing selections are preserved and still count toward the 5-Circle limit.';
  }

  // Save all destinations together; private means no public or Circle references.
  Future<void> _save({bool private = false}) async {
    if (widget.store.saving) return;
    if (!private && !_hasValidCircleCount) return;
    if (_saveError != null) {
      setState(() => _saveError = null);
    }
    final saved = await saveAction(
      context,
      widget.store,
      () => widget.store.share(
        widget.post,
        publicly: private ? false : _publicly,
        circleIds: private ? {} : Set<String>.from(_circles),
      ),
    );
    if (!mounted) return;
    if (!saved) {
      final detail = widget.store.error;
      setState(() {
        _saveError = detail == null
            ? "Could not save. We couldn't confirm your changes. Please check your sharing settings and try again."
            : "Could not save ($detail). We couldn't confirm your changes. Please check your sharing settings and try again.";
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final count = _circles.length;
    final atLimit = count >= _maxCircles;
    final memberCircles = widget.store.circles
        .where((group) => group.members.contains(widget.store.currentUserId))
        .toList();
    final memberIds = {for (final group in memberCircles) group.id};
    final writableMemberIds = {
      for (final group in memberCircles)
        if (group.canWrite(widget.store.currentUserId)) group.id,
    };
    final unavailableCount = _circles
        .where((id) => !memberIds.contains(id))
        .length;
    final readOnlyCount = _circles
        .where((id) => memberIds.contains(id) && !writableMemberIds.contains(id))
        .length;
    final lockedCount = unavailableCount + readOnlyCount;
    final lockedNotice = _lockedSelectionNotice(
      unavailableCount: unavailableCount,
      readOnlyCount: readOnlyCount,
    );
    final cannotReduceOverLimit = count > _maxCircles && lockedCount > _maxCircles;

    return Scaffold(
      appBar: AppBar(title: const Text('Who can see it?')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(widget.post.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          SwitchListTile(
            title: const Text('Post to everyone'),
            contentPadding: EdgeInsets.zero,
            subtitle: const Text('Appears in the public feed.'),
            value: _publicly,
            onChanged: (value) => setState(() => _publicly = value),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Attach to circles'),
              Text('$count/$_maxCircles selected'),
            ],
          ),
          const Text('You need Full access. Choose up to five circles per item.'),
          if (lockedNotice != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(lockedNotice),
            ),
          if (count == _maxCircles)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                '5/5 limit reached. Deselect a circle to choose another.',
              ),
            )
          else if (cannotReduceOverLimit)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'More than five circles are selected, and $lockedCount cannot be changed here, so this selection cannot be reduced to five or fewer to save selected destinations.',
              ),
            )
          else if (count > _maxCircles)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'More than five circles are selected. Deselect circles until five or fewer remain to save selected destinations.',
              ),
            ),
          for (final group in memberCircles)
            Builder(
              builder: (context) {
                final selected = _circles.contains(group.id);
                final canWrite = group.canWrite(widget.store.currentUserId);
                final canToggle = canWrite && (selected || !atLimit);
                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(group.name),
                  subtitle: !canWrite
                      ? const Text('No writing privileges')
                      : (!selected && atLimit)
                      ? const Text('5-circle limit reached')
                      : null,
                  value: selected,
                  onChanged: canToggle
                      ? (value) => setState(() {
                          if (value == true) {
                            if (_circles.length < _maxCircles) {
                              _circles.add(group.id);
                            }
                          } else {
                            _circles.remove(group.id);
                          }
                        })
                      : null,
                );
              },
            ),
          const SizedBox(height: 24),
          if (_saveError != null) ...[
            Text(
              _saveError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
          ],
          Text(_audienceSummary()),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _hasValidCircleCount ? _save : null,
            child: const Text('Save selected destinations'),
          ),
          const SizedBox(height: 12),
          Text(
            'Save for yourself ignores the selections above. After saving, this post will not appear in the public feed or any Circles.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          OutlinedButton(
            onPressed: () => _save(private: true),
            child: const Text('Save for yourself'),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () async {
              final confirmed =
                  widget.post.draft || await confirmPostDeletion(context);
              if (!confirmed || !context.mounted) return;
              if (!await saveAction(
                    context,
                    widget.store,
                    () => widget.store.deletePost(widget.post),
                  ) ||
                  !context.mounted) {
                return;
              }
              Navigator.of(context).pop(false);
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmPostDeletion(BuildContext context) => confirmAction(
  context,
  'Are you sure?',
  'This permanently deletes this goal or prayer, including its replies, likes, updates, and check-ins, from everywhere it was shared.',
  confirmLabel: 'Delete',
);

class PostScreen extends StatefulWidget {
  const PostScreen({
    super.key,
    required this.store,
    required this.post,
    this.circle,
  });
  final AppStore store;
  final Post post;
  final Circle? circle;
  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  final _comment = TextEditingController();
  final _commentsKey = GlobalKey();
  late final CommentPage _comments;
  @override
  void initState() {
    super.initState();
    _comments = widget.store.openComments(widget.post);
  }

  @override
  void dispose() {
    _comments.dispose();
    _comment.dispose();
    super.dispose();
  }

  void _scrollToComments() => Scrollable.ensureVisible(
    _commentsKey.currentContext!,
    duration: const Duration(milliseconds: 250),
  );

  // Updates append to a prayer; check-ins answer the latest scheduled period.
  Future<void> _update() async {
    final post = widget.post;
    if (post.kind == PostKind.goal) {
      post.settleMisses(widget.store.now);
      if (post.pendingDay(widget.store.now) == null) {
        final nextInstant = post.nextCheckInAt(widget.store.now);
        final next = nextInstant == null
            ? null
            : PacificCalendar.wallTime(nextInstant);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              next == null
                  ? 'This goal has ended. There are no check-ins waiting.'
                  : 'Next check-in opens ${dateLabel(next)} at ${TimeOfDay.fromDateTime(next).format(context)} Pacific time.',
            ),
          ),
        );
        return;
      }
      final answer = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Did you complete ${post.title} for this check-in?'),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yes'),
            ),
          ],
        ),
      );
      if (answer != null) widget.store.checkIn(post, answer);
    } else {
      await pushScreen(
        context,
        (_) => PrayerUpdateScreen(store: widget.store, post: post),
      );
    }
  }

  Widget _commentSection(Post post) => AnimatedBuilder(
    animation: _comments,
    builder: (context, _) {
      final comments = widget.store.visibleComments(_comments.comments);
      return Column(
        key: _commentsKey,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Comments', style: Theme.of(context).textTheme.titleMedium),
          Text(
            _comments.latest
                ? 'Latest comments · oldest first'
                : 'Older comments · oldest first',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (_comments.loading) const LinearProgressIndicator(),
          if (_comments.error != null) Text(_comments.error!),
          if (!_comments.loading && _comments.error == null && comments.isEmpty)
            const EmptyState('No comments yet.'),
          for (final comment in comments)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonButton(
                  person: widget.store.person(comment.authorId),
                  onTap: () =>
                      openProfile(context, widget.store, comment.authorId),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 16, bottom: 8),
                  child: Text(comment.text),
                ),
                ReportContentButton(
                  store: widget.store,
                  target: ReportTarget(
                    ReportKind.comment,
                    comment.id,
                    parentId: post.id,
                  ),
                ),
                const Divider(),
              ],
            ),
          Wrap(
            spacing: 8,
            children: [
              if (_comments.hasOlder)
                TextButton(
                  onPressed: _comments.loading ? null : _comments.older,
                  child: const Text('Older comments'),
                ),
              if (!_comments.latest) ...[
                TextButton(
                  onPressed: _comments.loading ? null : _comments.newer,
                  child: const Text('Newer comments'),
                ),
                TextButton(
                  onPressed: _comments.showLatest,
                  child: const Text('Latest comments'),
                ),
              ],
            ],
          ),
        ],
      );
    },
  );

  // The detail page always reflects the canonical post, regardless of entry point.
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final post = widget.post;
      if (!widget.store.safety.ready ||
          !widget.store.visiblePost(post) ||
          (!post.draft && !widget.store.posts.contains(post))) {
        return Scaffold(
          appBar: AppBar(title: const Text('Item unavailable')),
          body: const Center(
            child: Text(
              'This item was removed or is no longer shared with you.',
            ),
          ),
        );
      }
      final own = post.authorId == widget.store.currentUserId;
      if (post.deleting) {
        return Scaffold(
          appBar: AppBar(title: Text(post.title)),
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              own
                  ? 'This post is being deleted. Keep the app open. If deletion was interrupted, open Account → Friends, requests, and posts → Delete posts to finish it.'
                  : 'This post is being deleted and no longer accepts activity.',
            ),
          ),
        );
      }
      final updates = widget.store.visibleUpdates(post);
      final canComment =
          widget.store.safety.canPost &&
          (widget.circle == null ||
              widget.circle!.canWrite(widget.store.currentUserId));
      return Scaffold(
        appBar: AppBar(
          title: Text(post.kind == PostKind.goal ? 'Goal' : 'Prayer'),
        ),
        // Build the whole detail column so the Comments button can find its anchor.
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PostCard(
                store: widget.store,
                post: post,
                onProfile: (id) => openProfile(context, widget.store, id),
                onOpen: () => _scrollToComments(),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!own &&
                      post.kind == PostKind.prayer &&
                      widget.store.homeActivity.follows.containsKey(post.id))
                    TextButton(
                      onPressed: () => widget.store.ignorePrayerUpdates(
                        post.id,
                        !(widget.store.homeActivity.follows[post.id]?.ignored ??
                            false),
                      ),
                      child: Text(
                        widget.store.homeActivity.follows[post.id]?.ignored ==
                                true
                            ? 'Follow updates'
                            : 'Ignore updates',
                      ),
                    ),
                  if (own)
                    FilledButton.icon(
                      onPressed: _update,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Update'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _scrollToComments(),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Comments'),
                  ),
                  if (own)
                    OutlinedButton(
                      onPressed: () async {
                        await pushScreen(
                          context,
                          (_) => SharingScreen(store: widget.store, post: post),
                        );
                        if (!widget.store.posts.contains(post) &&
                            context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                      child: const Text('Sharing / delete'),
                    ),
                  if (widget.circle != null &&
                      (own ||
                          widget.circle!.adminId == widget.store.currentUserId))
                    TextButton(
                      onPressed: () async {
                        if (await confirmAction(
                          context,
                          'Remove from this circle?',
                          'The item stays in its other destinations.',
                        )) {
                          if (!context.mounted) return;
                          final saved = await saveAction(
                            context,
                            widget.store,
                            () => widget.store.removeFromCircle(
                              post,
                              widget.circle!,
                            ),
                          );
                          if (saved && context.mounted) Navigator.pop(context);
                        }
                      },
                      child: const Text('Remove from circle'),
                    ),
                ],
              ),
              if (post.kind == PostKind.goal) ...[
                const SizedBox(height: 20),
                Text('${post.frequency.label} check-ins'),
                const Text(
                  'Mint = yes, muted = no, outlined = waiting. Each scheduled check-in opens at midnight and closes at the next midnight Pacific time.',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // Show the latest 30 scheduled check-ins, excluding off days.
                    for (
                      var index = (post.elapsedCheckIns(widget.store.now) - 30)
                          .clamp(0, post.plannedCheckIns);
                      index < post.elapsedCheckIns(widget.store.now);
                      index++
                    )
                      Tooltip(
                        message:
                            'Check-in ${index + 1} (day ${post.checkInDay(index) + 1}): ${post.checkIns[post.checkInDay(index)] == true
                                ? 'Yes'
                                : post.checkIns[post.checkInDay(index)] == false
                                ? 'No'
                                : 'waiting'}',
                        child: Chip(
                          label: Text(
                            '${index + 1}',
                            style: TextStyle(
                              color:
                                  post.checkIns[post.checkInDay(index)] == true
                                  ? Theme.of(context)
                                        .colorScheme
                                        .onPrimaryContainer
                                  : Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          backgroundColor:
                              post.checkIns[post.checkInDay(index)] == true
                              ? Theme.of(context).colorScheme.primaryContainer
                              : post.checkIns[post.checkInDay(index)] == false
                              ? Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                              : null,
                        ),
                      ),
                  ],
                ),
              ],
              if (updates.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Text('Prayer updates'),
                for (final update in updates.reversed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(update.text),
                    subtitle: Text(dateLabel(update.createdAt)),
                    trailing: ReportContentButton(
                      store: widget.store,
                      target: ReportTarget(
                        ReportKind.update,
                        update.id,
                        parentId: post.id,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 24),
              _commentSection(post),
              if (!canComment)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'View only · Circle writing privileges are required to comment.',
                  ),
                ),
              TextField(
                enabled: canComment,
                controller: _comment,
                maxLength: 5000,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Add a comment'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: canComment
                    ? () async {
                        final saved = await saveAction(
                          context,
                          widget.store,
                          () => widget.store.addComment(
                            post,
                            _comment.text,
                            circle: widget.circle,
                          ),
                        );
                        if (saved && mounted) _comment.clear();
                      }
                    : null,
                child: const Text('Post comment'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

String dateLabel(DateTime date) => '${date.month}/${date.day}/${date.year}';

class PrayerUpdateScreen extends StatefulWidget {
  const PrayerUpdateScreen({
    super.key,
    required this.store,
    required this.post,
  });
  final AppStore store;
  final Post post;
  @override
  State<PrayerUpdateScreen> createState() => _PrayerUpdateScreenState();
}

class _PrayerUpdateScreenState extends State<PrayerUpdateScreen> {
  final _text = TextEditingController();
  late bool _answered = widget.post.answered;
  late bool _temporaryPrayer = widget.post.prayerDuration != null;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Update prayer')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(widget.post.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 20),
        TextField(
          controller: _text,
          maxLength: 20000,
          minLines: 4,
          maxLines: 8,
          decoration: const InputDecoration(labelText: 'What has changed?'),
        ),
        SwitchListTile(
          title: const Text('Prayer answered'),
          value: _answered,
          onChanged: (value) => setState(() => _answered = value),
        ),
        if (widget.post.prayerDuration != null)
          SwitchListTile(
            title: const Text('Temporary prayer'),
            subtitle: Text(
              _temporaryPrayer
                  ? '${widget.post.prayerDurationLabel} · switch off to keep this prayer always.'
                  : 'Always · saving cancels automatic deletion.',
            ),
            value: _temporaryPrayer,
            onChanged: (value) => setState(() => _temporaryPrayer = value),
          ),
        const Text(
          'Updates keep the same comments and likes and resurface the public prayer.',
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () async {
            if (!await saveAction(
                  context,
                  widget.store,
                  () => widget.store.updatePrayer(
                    widget.post,
                    _text.text,
                    _answered,
                    makePermanent:
                        widget.post.prayerDuration != null && !_temporaryPrayer,
                  ),
                ) ||
                !context.mounted) {
              return;
            }
            Navigator.pop(context);
          },
          child: const Text('Save update'),
        ),
      ],
    ),
  );
}
