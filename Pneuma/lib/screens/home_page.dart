import 'package:flutter/material.dart';

import '../models/app_store.dart';
import '../models/home_activity.dart';
import '../models/notification_preferences.dart';
import '../widgets/notification_dot.dart';
import '../widgets/post_card.dart';
import '../widgets/pneuma_icons.dart';
import 'post_screens.dart';

enum _HomeTab {
  prayers('Prayers', PneumaIcons.prayers),
  goals('Goals', PneumaIcons.goals),
  inbox('Inbox', PneumaIcons.inbox);

  const _HomeTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    required this.onCreate,
    this.onExploreFeed,
  });
  final AppStore store;
  final ValueChanged<PostKind> onCreate;
  final VoidCallback? onExploreFeed;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  _HomeTab _tab = _HomeTab.inbox;
  HomeActivityKind? _filter;
  final _sort = [HomeListSort.newest, HomeListSort.newest];
  @override
  void initState() {
    super.initState();
    widget.store.refreshCommentCounts();
  }

  void _open(Post post, List<HomeActivityItem> inbox) {
    for (final item in [
      ...inbox,
      ...widget.store.homeActivity.inbox(widget.store, forBadge: true),
    ].where((item) => item.post.id == post.id)) {
      widget.store.markActivityRead(item.key, item.at);
    }
    openPost(context, widget.store, post);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final inbox = store.homeActivity.inbox(store);
    final kind = _tab == _HomeTab.prayers ? PostKind.prayer : PostKind.goal;
    final sortIndex = _tab == _HomeTab.prayers ? 0 : 1;
    final posts = _tab == _HomeTab.inbox
        ? inbox
              .where((item) => _filter == null || item.kind == _filter)
              .map((item) => item.post)
              .toList()
        : store.homeActivity.library(store, kind, _sort[sortIndex]);
    final badgeInbox = store.homeActivity.inbox(store, forBadge: true);
    final badges = [
      badgeInbox.any((item) => item.kind == HomeActivityKind.prayer),
      badgeInbox.any(
        (item) =>
            item.kind == HomeActivityKind.progress ||
            item.kind == HomeActivityKind.goalComment,
      ),
      badgeInbox.isNotEmpty,
    ];
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _tab.label.toUpperCase(),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: colors.primary, width: 3),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(9),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      for (final tab in _HomeTab.values)
                        Expanded(
                          child: Semantics(
                            label: tab.label,
                            button: true,
                            selected: _tab == tab,
                            inMutuallyExclusiveGroup: true,
                            child: Tooltip(
                              message: tab.label,
                              excludeFromSemantics: true,
                              child: InkWell(
                                key: ValueKey('home-tab-${tab.name}'),
                                onTap: () => setState(() {
                                  _tab = tab;
                                  _filter = null;
                                }),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 3,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        SizedBox(
                                          width: 28,
                                          height: 24,
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              Icon(
                                                tab.icon,
                                                size: 22,
                                                color: colors.primary,
                                              ),
                                              if (badges[tab.index])
                                                const Positioned(
                                                  top: 0,
                                                  right: 0,
                                                  child: NotificationDot(
                                                    visible: true,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        ExcludeSemantics(
                                          child: Text(
                                            tab.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  fontSize: 11,
                                                  height: 1.05,
                                                  color: colors.primary,
                                                  fontWeight: _tab == tab
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  for (final tab in _HomeTab.values)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Container(
                          height: 5,
                          decoration: BoxDecoration(
                            color: _tab == tab
                                ? colors.primary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _tab == _HomeTab.inbox
                      ? (_filter == null ? 'All' : _filter!.label)
                      : switch (_sort[sortIndex]) {
                          HomeListSort.newest => 'Newest first',
                          HomeListSort.comments => 'Most comments',
                          HomeListSort.priority =>
                            _tab == _HomeTab.prayers
                                ? 'Unanswered first'
                                : 'In progress first',
                        },
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (_tab == _HomeTab.inbox)
                PopupMenuButton<int>(
                  tooltip: 'Filter inbox',
                  icon: const Icon(Icons.filter_list),
                  onSelected: (value) => setState(
                    () => _filter = value < 0
                        ? null
                        : HomeActivityKind.values[value],
                  ),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: -1, child: Text('All')),
                    for (final value in HomeActivityKind.values)
                      PopupMenuItem(
                        value: value.index,
                        child: Text(value.label),
                      ),
                  ],
                )
              else
                PopupMenuButton<HomeListSort>(
                  tooltip:
                      'Sort ${_tab == _HomeTab.prayers ? 'prayers' : 'goals'}',
                  icon: const Icon(Icons.sort),
                  onSelected: (value) =>
                      setState(() => _sort[sortIndex] = value),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: HomeListSort.newest,
                      child: Text('Date created'),
                    ),
                    const PopupMenuItem(
                      value: HomeListSort.comments,
                      child: Text('Most comments'),
                    ),
                    PopupMenuItem(
                      value: HomeListSort.priority,
                      child: Text(
                        _tab == _HomeTab.prayers
                            ? 'Unanswered first'
                            : 'In progress first',
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (MediaQuery.sizeOf(context).width >= 900 && _tab != _HomeTab.inbox)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => widget.onCreate(kind),
                icon: const Icon(PneumaIcons.create),
                label: Text(
                  _tab == _HomeTab.prayers ? 'New prayer' : 'New goal',
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView(
            key: PageStorageKey('home-${_tab.name}'),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              const SizedBox(height: 8),
              if (_tab == _HomeTab.inbox &&
                  !store.homeActivity.ready &&
                  store.error == null)
                const LinearProgressIndicator()
              else if (_tab == _HomeTab.inbox &&
                  store.error != null &&
                  posts.isEmpty)
                EmptyState(store.error!)
              else if (_tab == _HomeTab.inbox &&
                  !store.notifications.allows(NotificationOption.inbox))
                const EmptyState(
                  'Inbox notifications are off. Your prayers and goals are still available.',
                )
              else if (_tab == _HomeTab.inbox &&
                  posts.isEmpty &&
                  _filter != null)
                Column(
                  children: [
                    EmptyState(
                      'No ${_filter!.label.toLowerCase()} updates in your inbox.',
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => setState(() => _filter = null),
                      child: const Text('Show all updates'),
                    ),
                  ],
                )
              else if (_tab == _HomeTab.inbox && posts.isEmpty)
                Column(
                  children: [
                    const EmptyState('You’re all caught up.'),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () => widget.onCreate(PostKind.prayer),
                          icon: const Icon(PneumaIcons.create),
                          label: const Text('New prayer'),
                        ),
                        if (widget.onExploreFeed != null)
                          OutlinedButton(
                            onPressed: widget.onExploreFeed,
                            child: const Text('Explore feed'),
                          ),
                      ],
                    ),
                  ],
                )
              else if (posts.isEmpty)
                EmptyState(
                  _tab == _HomeTab.prayers
                      ? 'No prayers yet.'
                      : 'No goals yet.',
                ),
              for (final post in posts)
                Builder(
                  builder: (context) {
                    final compactDesktop =
                        MediaQuery.sizeOf(context).width >= 900 &&
                        _tab != _HomeTab.inbox;
                    return Card(
                      margin: EdgeInsets.only(bottom: compactDesktop ? 10 : 16),
                      elevation: 0,
                      color: colors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(32),
                        side: BorderSide(color: colors.primary, width: 2.5),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: compactDesktop ? 68 : 128,
                        ),
                        child: ListTile(
                          contentPadding: compactDesktop
                              ? const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                )
                              : const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 24,
                                ),
                          title: Text(
                            post.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontSize: 17),
                          ),
                          subtitle: post.description.trim().isEmpty
                              ? null
                              : Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    post.description,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              NotificationDot(
                                visible: badgeInbox.any(
                                  (item) => item.post.id == post.id,
                                ),
                              ),
                              if (_tab == _HomeTab.inbox &&
                                  post.kind == PostKind.prayer &&
                                  post.authorId != store.currentUserId)
                                PopupMenuButton<String>(
                                  tooltip: 'Prayer options',
                                  onSelected: (_) =>
                                      store.ignorePrayerUpdates(post.id, true),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'ignore',
                                      child: Text('Ignore updates'),
                                    ),
                                  ],
                                ),
                              const SizedBox(width: 8),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                          onTap: () => _open(post, inbox),
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 8),
              if (_tab != _HomeTab.inbox &&
                  MediaQuery.sizeOf(context).width < 900)
                OutlinedButton.icon(
                  onPressed: () => widget.onCreate(kind),
                  icon: const Icon(PneumaIcons.create),
                  label: Text(
                    _tab == _HomeTab.prayers ? 'New prayer' : 'New goal',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
