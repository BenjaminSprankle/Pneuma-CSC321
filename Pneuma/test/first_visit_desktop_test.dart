import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/models/app_store.dart';
import 'package:prayer_app/models/notification_preferences.dart';
import 'package:prayer_app/screens/feed_screen.dart';
import 'package:prayer_app/screens/home_screen.dart';
import 'package:prayer_app/screens/post_screens.dart';

import 'app_session_test.dart' as fixtures;

class BatchThreeStore extends fixtures.LoadedStore {
  BatchThreeStore({
    bool activityReady = true,
    String? storeError,
    bool allowInboxNotifications = true,
  }) : _error = storeError {
    now = DateTime.utc(2026, 12, 13, 18);
    homeActivity.ready = activityReady;
    notifications.rules['global'] = NotificationRule(
      enabled: true,
      options: {NotificationOption.inbox: allowInboxNotifications},
    );
  }

  String? _error;
  bool loadingFeed = false;
  bool hasMore = false;
  String? feedError;
  final List<(bool friendsOnly, String? tag)> configureCalls = [];

  @override
  String? get error => _error;

  @override
  bool get deletionPending => false;

  @override
  bool get deletingAccount => false;

  @override
  bool get canDeleteAccount => false;

  @override
  void recordFeedSkip(Post post) {}

  set errorValue(String? value) {
    _error = value;
    notifyListeners();
  }

  @override
  bool get loadingMoreFeed => loadingFeed;

  @override
  bool get hasMoreFeed => hasMore;

  @override
  String? get feedLoadError => feedError;

  @override
  Future<void> configureFeed({required bool friendsOnly, String? tag}) async {
    configureCalls.add((friendsOnly, tag));
  }
}

ThemeData _theme({Brightness brightness = Brightness.light}) => ThemeData(
  fontFamily: 'D-DIN',
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xff013a40),
    brightness: brightness,
  ),
);

Future<void> _pumpHomeScreen(
  WidgetTester tester,
  BatchThreeStore store, {
  Size size = const Size(390, 844),
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: _theme(),
      home: HomeScreen(
        user: fixtures.LocalUser('alice'),
        store: store,
        themeMode: ThemeMode.light,
        onThemeChanged: (_) {},
        onSignOut: () async {},
      ),
    ),
  );
  await tester.pump();
  await tester.runAsync(
    () => precacheImage(
      const AssetImage('assets/branding/ruach-v094.png'),
      tester.element(find.byType(HomeScreen)),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() async {
    for (final entry in {
      'PneumaIcons': 'assets/fonts/PneumaIcons.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      'D-DIN Condensed': 'assets/fonts/D-DINCondensed-Bold.otf',
      'D-DIN': 'assets/fonts/D-DIN.otf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load(entry.value))).load();
    }
  });

  testWidgets('empty unfiltered Inbox offers existing-route actions and stays distinct from loading, error, filtered, and notifications-off states', (
    tester,
  ) async {
    // 1. Loading state
    final loadingStore = BatchThreeStore(activityReady: false);
    await _pumpHomeScreen(tester, loadingStore, settle: false);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('You’re all caught up.'), findsNothing);
    expect(find.text('New prayer'), findsNothing);
    expect(find.text('Explore feed'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    loadingStore.localSafety.dispose();

    // 2. Error state
    final errorStore = BatchThreeStore(
      activityReady: false,
      storeError: 'Unable to load inbox updates.',
    );
    await _pumpHomeScreen(tester, errorStore);
    expect(find.text('Unable to load inbox updates.'), findsWidgets);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('You’re all caught up.'), findsNothing);
    expect(find.text('New prayer'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    errorStore.localSafety.dispose();

    // 3. Notifications-off state
    final mutedStore = BatchThreeStore(
      activityReady: true,
      allowInboxNotifications: false,
    );
    await _pumpHomeScreen(tester, mutedStore);
    expect(
      find.text(
        'Inbox notifications are off. Your prayers and goals are still available.',
      ),
      findsOneWidget,
    );
    expect(find.text('You’re all caught up.'), findsNothing);
    expect(find.text('New prayer'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    mutedStore.localSafety.dispose();

    // 4. Filtered empty vs Unfiltered empty + existing-route actions
    final emptyStore = BatchThreeStore(activityReady: true);
    await _pumpHomeScreen(tester, emptyStore);
    expect(find.text('You’re all caught up.'), findsOneWidget);
    expect(find.text('New prayer'), findsOneWidget);
    expect(find.text('Explore feed'), findsOneWidget);

    // Filter to Progress -> distinct filtered state; clearing returns unfiltered CTA.
    await tester.tap(find.byTooltip('Filter inbox'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Progress').last);
    await tester.pumpAndSettle();
    expect(find.text('No progress updates in your inbox.'), findsOneWidget);
    expect(find.text('Show all updates'), findsOneWidget);
    expect(find.text('New prayer'), findsNothing);

    await tester.tap(find.text('Show all updates'));
    await tester.pumpAndSettle();
    expect(find.text('You’re all caught up.'), findsOneWidget);

    // Action 1: New prayer opens existing CreatePostScreen(PostKind.prayer).
    await tester.tap(find.text('New prayer'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CreatePostScreen>(find.byType(CreatePostScreen)).kind,
      PostKind.prayer,
    );
    Navigator.of(tester.element(find.byType(CreatePostScreen))).pop();
    await tester.pumpAndSettle();

    // Action 2: Explore feed navigates to existing FeedPage.
    await tester.tap(find.text('Explore feed'));
    await tester.pumpAndSettle();
    expect(find.byType(FeedPage), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    emptyStore.localSafety.dispose();
  });

  testWidgets('For You with no friends offers View public feed button that toggles only on tap and preserves search, paging, and post audiences', (
    tester,
  ) async {
    final store = BatchThreeStore()
      ..posts.addAll([
        Post(
          id: 'pub-1',
          authorId: 'stranger-1',
          kind: PostKind.prayer,
          title: 'Public Answered 1',
          description: 'First public #hope prayer.',
          createdAt: DateTime.utc(2026, 12, 12),
          tags: ['hope'],
          isPublic: true,
          answered: true,
        ),
        Post(
          id: 'pub-2',
          authorId: 'stranger-2',
          kind: PostKind.prayer,
          title: 'Public Answered 2',
          description: 'Second public #hope prayer.',
          createdAt: DateTime.utc(2026, 12, 11),
          tags: ['hope'],
          isPublic: true,
          answered: true,
        ),
        Post(
          id: 'circle-only',
          authorId: 'stranger-3',
          kind: PostKind.prayer,
          title: 'Private Circle Prayer',
          description: 'Not public #hope prayer.',
          createdAt: DateTime.utc(2026, 12, 13),
          tags: ['hope'],
          isPublic: false,
          answered: true,
        ),
      ]);

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Scaffold(body: FeedPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();

    // Remains in For You initially (never auto-switches).
    expect(find.text('For You'), findsOneWidget);
    expect(
      find.text('No friends yet. Add friends, or switch to Public.'),
      findsOneWidget,
    );
    expect(find.text('View public feed'), findsOneWidget);
    expect(store.configureCalls, [(true, null)]);

    // Enter a search tag while still in For You, then tap View public feed.
    await tester.enterText(find.byType(TextField), '#hope');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(store.configureCalls.last, (true, 'hope'));

    await tester.tap(find.text('View public feed'));
    await tester.pumpAndSettle();

    expect(find.text('Public'), findsOneWidget);
    expect(find.text('View public feed'), findsNothing);
    expect(store.configureCalls.last, (false, 'hope'));
    // Preserves post audiences: only the 2 public #hope posts appear, never circle-only.
    expect(find.text('Public Answered 1'), findsOneWidget);
    expect(find.text('Private Circle Prayer'), findsNothing);
    expect(find.text('Swipe up · 1 / 2'), findsOneWidget);

    // Paging works on the switched public feed.
    await tester.tap(find.byTooltip('Next post'));
    await tester.pumpAndSettle();
    expect(find.text('Public Answered 2'), findsOneWidget);
    expect(find.text('Swipe up · 2 / 2'), findsOneWidget);

    // Loading state hides the View public feed button.
    final loadingFeedStore = BatchThreeStore()..loadingFeed = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Scaffold(body: FeedPage(store: loadingFeedStore)),
      ),
    );
    await tester.pump();
    expect(find.text('Loading posts…'), findsOneWidget);
    expect(find.text('View public feed'), findsNothing);

    // feedLoadError state hides View public feed while preserving retry behavior.
    final errorFeedStore = BatchThreeStore()
      ..hasMore = true
      ..feedError = 'Feed load failed.';
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Scaffold(body: FeedPage(store: errorFeedStore)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('View public feed'), findsNothing);
    expect(find.text('Retry loading posts'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    store.localSafety.dispose();
    loadingFeedStore.localSafety.dispose();
    errorFeedStore.localSafety.dispose();
  });

  testWidgets('desktop breakpoint reduces Prayers/Goals card padding and places New action above list while preserving mobile and Inbox', (
    tester,
  ) async {
    final store = BatchThreeStore()
      ..posts.addAll([
        Post(
            id: 'p1',
            authorId: 'alice',
            kind: PostKind.prayer,
            title: 'Desktop Prayer',
            description: 'Short description.',
            createdAt: DateTime.utc(2026, 12, 12),
          )
          ..latestOtherCommentAt = DateTime.utc(2026, 12, 13)
          ..latestOtherCommentAuthorId = 'bob',
        Post(
          id: 'g1',
          authorId: 'alice',
          kind: PostKind.goal,
          title: 'Desktop Goal',
          description: 'Short goal.',
          createdAt: DateTime.utc(2026, 12, 12),
        ),
      ]);

    // Desktop (>= 900): Inbox preserves original card padding & minHeight 128.
    await _pumpHomeScreen(tester, store, size: const Size(1280, 900));
    final inboxTile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Desktop Prayer'),
    );
    expect(
      inboxTile.contentPadding,
      const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    );
    expect(
      tester.getSize(find.byType(Card).first).height,
      greaterThanOrEqualTo(128),
    );

    // Desktop Prayers: compact card padding + New prayer above ListView.
    await tester.tap(find.byKey(const ValueKey('home-tab-prayers')));
    await tester.pumpAndSettle();
    final desktopPrayerTile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Desktop Prayer'),
    );
    expect(
      desktopPrayerTile.contentPadding,
      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    );
    expect(tester.getSize(find.byType(Card).first).height, lessThan(128));
    expect(
      tester.getBottomRight(find.widgetWithText(OutlinedButton, 'New prayer')).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(ListView)).dy + 0.5),
    );

    // Desktop Goals: compact card padding + New goal above ListView.
    await tester.tap(find.byKey(const ValueKey('home-tab-goals')));
    await tester.pumpAndSettle();
    final desktopGoalTile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Desktop Goal'),
    );
    expect(
      desktopGoalTile.contentPadding,
      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    );
    expect(tester.getSize(find.byType(Card).first).height, lessThan(128));
    expect(
      tester.getBottomRight(find.widgetWithText(OutlinedButton, 'New goal')).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(ListView)).dy + 0.5),
    );

    await tester.pumpWidget(const SizedBox());
    store.localSafety.dispose();

    // Mobile (< 900): preserves original padding and New button below card.
    final mobileStore = BatchThreeStore()
      ..posts.add(
        Post(
          id: 'p1',
          authorId: 'alice',
          kind: PostKind.prayer,
          title: 'Desktop Prayer',
          description: 'Short description.',
          createdAt: DateTime.utc(2026, 12, 12),
        ),
      );
    await _pumpHomeScreen(tester, mobileStore, size: const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('home-tab-prayers')));
    await tester.pumpAndSettle();
    final mobilePrayerTile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'Desktop Prayer'),
    );
    expect(
      mobilePrayerTile.contentPadding,
      const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    );
    expect(
      tester.getSize(find.byType(Card).first).height,
      greaterThanOrEqualTo(128),
    );
    expect(
      tester.getTopLeft(find.widgetWithText(OutlinedButton, 'New prayer')).dy,
      greaterThan(tester.getBottomRight(find.byType(Card).first).dy),
    );

    await tester.pumpWidget(const SizedBox());
    mobileStore.localSafety.dispose();
  });
}
