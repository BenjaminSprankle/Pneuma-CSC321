// The text feed uses a vertical PageView, with arrows as an accessible alternative.
import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_store.dart';
import '../models/feed_order.dart';
import '../models/feed_search.dart';
import '../widgets/hashtag_field.dart';
import '../widgets/hashtag_links.dart';
import '../widgets/post_card.dart';
import 'post_screens.dart';
import 'account_screens.dart';

class FeedPage extends StatefulWidget {
  const FeedPage({super.key, required this.store});
  final AppStore store;
  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> with WidgetsBindingObserver {
  final _pages = PageController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _friendsOnly = true;
  String _search = '';
  final _orders = <int, FeedOrder<Post>>{};
  final _interacted = <String>{};
  Timer? _skipWindow;
  List<Post> _visible = [];
  String? _currentId;
  bool _repairingPosition = false;
  int _tab = 0;
  int _index = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_receiveTag);
    final requested = widget.store.feedTagRequest;
    if (requested != null) {
      _search = '#$requested';
      _searchController.text = _search;
      widget.store.feedTagRequest = null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _configureFeed();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app is not evidence of disinterest.
    if (state != AppLifecycleState.resumed && _currentId != null) {
      _interacted.add(_currentId!);
      _skipWindow?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.store.removeListener(_receiveTag);
    _searchDebounce?.cancel();
    _searchController.dispose();
    _skipWindow?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _receiveTag() {
    final tag = widget.store.feedTagRequest;
    if (tag == null || !mounted) return;
    widget.store.feedTagRequest = null;
    _applyTag(tag);
  }

  void _applyTag(String tag) {
    _searchController.value = TextEditingValue(
      text: '#$tag',
      selection: TextSelection.collapsed(offset: tag.length + 1),
    );
    FocusManager.instance.primaryFocus?.unfocus();
    _applySearch(_searchController.text);
  }

  void _searchChanged(String text) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _applySearch(text);
    });
  }

  void _resetPosition() {
    _orders.clear();
    _visible = [];
    _index = 0;
    _currentId = null;
    _skipWindow?.cancel();
    if (_pages.hasClients) _pages.jumpToPage(0);
  }

  void _configureFeed() => unawaited(
    widget.store.configureFeed(
      friendsOnly: _friendsOnly,
      tag: FeedSearch(_search).queryTag,
    ),
  );

  void _applySearch(String text) {
    _searchDebounce?.cancel();
    setState(() {
      _search = text.trim();
      _resetPosition();
    });
    _configureFeed();
  }

  void _toggleFeed() {
    setState(() {
      _friendsOnly = !_friendsOnly;
      _resetPosition();
    });
    _configureFeed();
  }

  // Tab changes reset the feed to its first item.
  void _select(Set<int> value) {
    setState(() {
      _tab = value.first;
      _index = 0;
      _currentId = null;
      _skipWindow?.cancel();
    });
    if (_pages.hasClients) _pages.jumpToPage(0);
  }

  void _pageChanged(int value) {
    if (_repairingPosition || value >= _visible.length) return;
    final previous = _visible
        .where((post) => post.id == _currentId)
        .firstOrNull;
    if (value > _index &&
        previous != null &&
        (_skipWindow?.isActive ?? false) &&
        !_interacted.contains(previous.id)) {
      widget.store.recordFeedSkip(previous);
    }
    setState(() {
      _index = value;
      _currentId = _visible[value].id;
      _startViewing();
    });
    if (value >= _visible.length - 3 && widget.store.feedLoadError == null) {
      widget.store.loadMoreFeed();
    }
  }

  void _openDetails(Post post) {
    _interacted.add(post.id);
    openPost(context, widget.store, post);
  }

  void _startViewing() {
    _skipWindow?.cancel();
    _skipWindow = Timer(const Duration(seconds: 5), () {});
  }

  // Realtime removals may shift the current card's index. Preserve that card.
  void _syncPosition(List<Post> posts) {
    _visible = posts;
    if (posts.isEmpty) {
      _currentId = null;
      _index = 0;
      _skipWindow?.cancel();
      return;
    }
    var index = posts.indexWhere((post) => post.id == _currentId);
    if (index < 0) index = _index.clamp(0, posts.length - 1);
    if (_currentId != posts[index].id) {
      _currentId = posts[index].id;
      _startViewing();
    }
    if (index != _index ||
        (_pages.hasClients && _pages.page?.round() != index)) {
      _index = index;
      _repairingPosition = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_pages.hasClients) _pages.jumpToPage(_index);
        _repairingPosition = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _orders.putIfAbsent(
      _tab,
      () => FeedOrder<Post>(id: (p) => p.id),
    );
    final posts = order.update(
      widget.store.feedPosts(_tab, friendsOnly: _friendsOnly, search: _search),
    );
    _syncPosition(posts);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Tooltip(
                message: _friendsOnly
                    ? 'Switch to Public'
                    : 'Switch to For You',
                child: FilledButton.tonalIcon(
                  key: const ValueKey('feed-mode'),
                  onPressed: _toggleFeed,
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: Text(_friendsOnly ? 'For You' : 'Public'),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: HashtagField(
            store: widget.store,
            controller: _searchController,
            search: true,
            label: 'Search Feed',
            hint: 'Search posts or #tags',
            onChanged: _searchChanged,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SegmentedButton<int>(
            style: SegmentedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            segments: const [
              ButtonSegment(value: 0, label: Text('Answered')),
              ButtonSegment(value: 1, label: Text('Goals')),
              ButtonSegment(value: 2, label: Text('Unanswered')),
            ],
            selected: {_tab},
            showSelectedIcon: false,
            onSelectionChanged: _select,
          ),
        ),
        Expanded(
          child: posts.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        EmptyState(
                          widget.store.loadingMoreFeed
                              ? 'Loading posts…'
                              : _friendsOnly && widget.store.friends.isEmpty
                              ? 'No friends yet. Add friends, or switch to Public.'
                              : widget.store.hasMoreFeed
                              ? 'No matching posts in this batch. Load more to explore.'
                              : _search.isNotEmpty
                              ? 'No posts match this search.'
                              : _friendsOnly
                              ? 'No friends’ public posts in this tab.'
                              : 'No public items in this tab.',
                        ),
                        if (!widget.store.loading &&
                            !widget.store.loadingMoreFeed &&
                            widget.store.feedLoadError == null &&
                            _friendsOnly &&
                            widget.store.friends.isEmpty) ...[
                          const SizedBox(height: 12),
                          FilledButton.tonal(
                            onPressed: _toggleFeed,
                            child: const Text('View public feed'),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : PageView.builder(
                  controller: _pages,
                  scrollDirection: Axis.vertical,
                  itemCount: posts.length,
                  onPageChanged: _pageChanged,
                  itemBuilder: (context, index) => _tile(posts[index]),
                ),
        ),
        if (widget.store.loadingMoreFeed)
          const Padding(
            padding: EdgeInsets.all(8),
            child: LinearProgressIndicator(),
          )
        else if (widget.store.hasMoreFeed &&
            (posts.isEmpty ||
                _index >= posts.length - 3 ||
                widget.store.feedLoadError != null))
          TextButton.icon(
            onPressed: widget.store.loadMoreFeed,
            icon: const Icon(Icons.refresh),
            label: Text(
              widget.store.feedLoadError == null
                  ? 'Load more'
                  : 'Retry loading posts',
            ),
          ),
        if (posts.isNotEmpty)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous post',
                onPressed: _index <= 0
                    ? null
                    : () => _pages.previousPage(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      ),
                icon: const Icon(Icons.keyboard_arrow_up),
              ),
              Flexible(
                child: Text(
                  'Swipe up · ${(_index + 1).clamp(1, posts.length)} / ${posts.length}',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                tooltip: 'Next post',
                onPressed: _index >= posts.length - 1
                    ? null
                    : () => _pages.nextPage(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      ),
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
            ],
          ),
      ],
    );
  }

  // Keep actions on the right and let long text scroll within the feed card.
  Widget _tile(Post post) {
    final goal = post.kind == PostKind.goal;
    final details = post.description;
    final limit = goal ? 100 : 1000;
    final long = details.characters.length > limit;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: PersonButton(
                  person: widget.store.person(post.authorId),
                  onTap: () {
                    _interacted.add(post.id);
                    openProfile(context, widget.store, post.authorId);
                  },
                ),
              ),
              const SizedBox(height: 8),
              Text(
                post.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: NotificationListener<UserScrollNotification>(
                          onNotification: (_) {
                            _interacted.add(post.id);
                            return false;
                          },
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  long
                                      ? '${details.characters.take(limit)}…'
                                      : details,
                                ),
                                if (long)
                                  TextButton.icon(
                                    onPressed: () => _openDetails(post),
                                    icon: const Icon(Icons.expand_more),
                                    label: const Text('Read more'),
                                  ),
                                if (post.tags.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: HashtagLinks(
                                      tags: post.tags,
                                      onSelected: (tag) {
                                        _interacted.add(post.id);
                                        _applyTag(tag);
                                      },
                                    ),
                                  ),
                                if (post.updates.isNotEmpty) ...[
                                  const Divider(),
                                  Text(
                                    'Latest update',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                  Text(post.updates.last.text),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SingleChildScrollView(
                      child: Column(
                        children: [
                          if (!goal) ...[
                            IconButton(
                              tooltip:
                                  post.likes.contains(
                                    widget.store.currentUserId,
                                  )
                                  ? 'Unlike prayer'
                                  : 'Like prayer',
                              onPressed: () {
                                _interacted.add(post.id);
                                widget.store.toggleLike(post);
                              },
                              icon: Icon(
                                post.likes.contains(widget.store.currentUserId)
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                              ),
                            ),
                            Text(compactCount(post.likes.length)),
                            const SizedBox(height: 8),
                          ],
                          IconButton(
                            tooltip: 'Open comments',
                            onPressed: () => _openDetails(post),
                            icon: const Icon(Icons.chat_bubble_outline),
                          ),
                          const Text('Comments'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (goal)
                GoalProgress(post: post, now: widget.store.now)
              else
                Text(post.answered ? 'Answered prayer' : 'Unanswered prayer'),
            ],
          ),
        ),
      ),
    );
  }
}
