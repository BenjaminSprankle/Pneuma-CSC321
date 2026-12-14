import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/models/app_store.dart';
import 'package:prayer_app/screens/post_screens.dart';

import 'app_session_test.dart' as fixtures;

class ShareCall {
  ShareCall({required this.post, required this.publicly, required this.circleIds});
  final Post post;
  final bool publicly;
  final Set<String> circleIds;
}

class SharingTestStore extends fixtures.LoadedStore {
  SharingTestStore() {
    now = DateTime.utc(2026, 12, 13);
  }

  final List<ShareCall> shareCalls = [];
  int flushCalls = 0;
  bool nextFlushResult = true;
  String? nextError;

  @override
  String? get error => nextError;

  @override
  void share(
    Post post, {
    required bool publicly,
    required Set<String> circleIds,
  }) {
    shareCalls.add(
      ShareCall(
        post: post,
        publicly: publicly,
        circleIds: Set<String>.from(circleIds),
      ),
    );
    if (nextFlushResult) {
      post.isPublic = publicly;
      post.circleIds
        ..clear()
        ..addAll(circleIds);
      post.draft = false;
    }
    notifyListeners();
  }

  @override
  Future<bool> flush() async {
    flushCalls++;
    return nextFlushResult;
  }
}

Circle _makeCircle(
  String id,
  String name, {
  bool canWrite = true,
  bool isMember = true,
  bool isPublic = false,
}) {
  final circle = Circle(
    id: id,
    name: name,
    adminId: canWrite ? 'alice' : 'bob',
    isPublic: isPublic,
    allCanWrite: canWrite,
  );
  if (isMember) circle.members.add('alice');
  if (!canWrite && isMember) {
    circle.access['alice'] = false;
  }
  return circle;
}

Post _makePost({
  bool isPublic = false,
  Set<String> circleIds = const {},
  bool draft = false,
}) {
  final post = Post(
    id: 'post-1',
    authorId: 'alice',
    kind: PostKind.prayer,
    title: 'Weekly encouragement',
    description: 'Pray for our group.',
    createdAt: DateTime.utc(2026, 12, 10),
    isPublic: isPublic,
    draft: draft,
  );
  post.circleIds.addAll(circleIds);
  return post;
}

Future<void> _pumpSharingScreen(
  WidgetTester tester, {
  required SharingTestStore store,
  required Post post,
  Circle? initialCircle,
  Size? surfaceSize,
  double textScale = 1.0,
}) async {
  if (surfaceSize != null) {
    tester.view.physicalSize = surfaceSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => SharingScreen(
                      store: store,
                      post: post,
                      initialCircle: initialCircle,
                    ),
                  ),
                );
              },
              child: const Text('Open sharing'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open sharing'));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder, {double delta = 200}) async {
  final scrollable = find.descendant(
    of: find.byType(SharingScreen),
    matching: find.byType(Scrollable),
  );
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, delta, scrollable: scrollable);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _scrollToTop(WidgetTester tester) async {
  final header = find.text('Post to everyone');
  final scrollable = find.descendant(
    of: find.byType(SharingScreen),
    matching: find.byType(Scrollable),
  );
  if (header.evaluate().isEmpty) {
    await tester.scrollUntilVisible(header, -200, scrollable: scrollable);
  }
  await tester.ensureVisible(header);
  await tester.pumpAndSettle();
}

Future<void> _tapCircle(WidgetTester tester, String name) async {
  final finder = find.widgetWithText(CheckboxListTile, name);
  await _scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapButton(WidgetTester tester, String label) async {
  final finder = find.byWidgetPredicate(
    (w) =>
        (w is FilledButton || w is OutlinedButton) &&
        find.descendant(of: find.byWidget(w), matching: find.text(label)).evaluate().isNotEmpty,
  );
  final textFinder = find.text(label);
  await _scrollTo(tester, textFinder);
  await _scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('blocks selecting a sixth circle and explains the 5/5 limit', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.addAll([
        for (var i = 1; i <= 6; i++) _makeCircle('c$i', 'Circle $i'),
      ]);
    final post = _makePost();

    await _pumpSharingScreen(tester, store: store, post: post);
    expect(find.text('0/5 selected'), findsOneWidget);
    expect(find.textContaining('five circles'), findsOneWidget);

    for (var i = 1; i <= 5; i++) {
      await _tapCircle(tester, 'Circle $i');
    }
    await _scrollToTop(tester);
    expect(find.text('5/5 selected'), findsOneWidget);
    expect(find.textContaining('5/5 limit reached'), findsOneWidget);

    await _tapCircle(tester, 'Circle 6');
    await _scrollToTop(tester);
    expect(find.text('5/5 selected'), findsOneWidget);
    await _scrollTo(tester, find.widgetWithText(CheckboxListTile, 'Circle 6'));
    final sixthTile = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'Circle 6'),
    );
    expect(sixthTile.value, isFalse);
    expect(sixthTile.onChanged, isNull);

    await _tapButton(tester, 'Save selected destinations');
    expect(store.shareCalls, hasLength(1));
    expect(store.shareCalls.single.publicly, isFalse);
    expect(store.shareCalls.single.circleIds, {'c1', 'c2', 'c3', 'c4', 'c5'});
  });

  testWidgets('allows deselecting at 5/5 and replacing with another eligible circle', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.addAll([
        for (var i = 1; i <= 6; i++) _makeCircle('c$i', 'Circle $i'),
      ]);
    final post = _makePost(circleIds: {'c1', 'c2', 'c3', 'c4', 'c5'});

    await _pumpSharingScreen(tester, store: store, post: post);
    expect(find.text('5/5 selected'), findsOneWidget);

    await _tapCircle(tester, 'Circle 2');
    await _scrollToTop(tester);
    expect(find.text('4/5 selected'), findsOneWidget);

    await _tapCircle(tester, 'Circle 6');
    await _scrollToTop(tester);
    expect(find.text('5/5 selected'), findsOneWidget);

    await _tapButton(tester, 'Save selected destinations');
    expect(store.shareCalls, hasLength(1));
    expect(store.shareCalls.single.circleIds, {'c1', 'c3', 'c4', 'c5', 'c6'});
  });

  testWidgets('preserves read-only membership restrictions for unselected and preselected circles', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.addAll([
        _makeCircle('ro-unselected', 'ReadOnly New', canWrite: false),
        _makeCircle('ro-existing', 'ReadOnly Existing', canWrite: false),
        _makeCircle('rw', 'Writable Circle', canWrite: true),
      ]);
    final post = _makePost(circleIds: {'ro-existing'});

    await _pumpSharingScreen(tester, store: store, post: post);
    expect(find.text('1/5 selected'), findsOneWidget);
    expect(find.text('No writing privileges'), findsNWidgets(2));

    final roNewTile = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'ReadOnly New'),
    );
    final roExistingTile = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'ReadOnly Existing'),
    );
    expect(roNewTile.value, isFalse);
    expect(roNewTile.onChanged, isNull);
    expect(roExistingTile.value, isTrue);
    expect(roExistingTile.onChanged, isNull);

    await _tapCircle(tester, 'ReadOnly New');
    await _tapCircle(tester, 'ReadOnly Existing');
    await _scrollToTop(tester);
    expect(find.text('1/5 selected'), findsOneWidget);

    await _tapCircle(tester, 'Writable Circle');
    await _scrollToTop(tester);
    expect(find.text('2/5 selected'), findsOneWidget);

    await _tapButton(tester, 'Save selected destinations');
    expect(store.shareCalls.single.circleIds, {'ro-existing', 'rw'});
  });

  testWidgets('handles initialCircle preselection and skips auto-add at 5/5', (
    tester,
  ) async {
    final circles = [
      for (var i = 1; i <= 6; i++) _makeCircle('c$i', 'Circle $i'),
    ];
    final storeUnderLimit = SharingTestStore()..circles.addAll(circles);
    final postUnderLimit = _makePost(circleIds: {'c1', 'c2'});

    await _pumpSharingScreen(
      tester,
      store: storeUnderLimit,
      post: postUnderLimit,
      initialCircle: circles[5],
    );
    expect(find.text('3/5 selected'), findsOneWidget);
    await _scrollTo(tester, find.widgetWithText(CheckboxListTile, 'Circle 6'));
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Circle 6'),
          )
          .value,
      isTrue,
    );

    final storeAtLimit = SharingTestStore()..circles.addAll(circles);
    final postAtLimit = _makePost(circleIds: {'c1', 'c2', 'c3', 'c4', 'c5'});

    await _pumpSharingScreen(
      tester,
      store: storeAtLimit,
      post: postAtLimit,
      initialCircle: circles[5],
    );
    expect(find.text('5/5 selected'), findsOneWidget);
    await _scrollTo(tester, find.widgetWithText(CheckboxListTile, 'Circle 6'));
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Circle 6'),
          )
          .value,
      isFalse,
    );
    await _tapButton(tester, 'Save selected destinations');
    expect(storeAtLimit.shareCalls.single.circleIds, {
      'c1',
      'c2',
      'c3',
      'c4',
      'c5',
    });

    final roCircle = _makeCircle('ro', 'ReadOnly Initial', canWrite: false);
    final storeRo = SharingTestStore()..circles.add(roCircle);
    await _pumpSharingScreen(
      tester,
      store: storeRo,
      post: _makePost(),
      initialCircle: roCircle,
    );
    expect(find.text('0/5 selected'), findsOneWidget);
  });

  testWidgets('duplicate circle IDs do not increase count', (tester) async {
    final c1 = _makeCircle('c1', 'Circle 1');
    final duplicateC1 = _makeCircle('c1', 'Circle 1 Mirror');
    final store = SharingTestStore()..circles.addAll([c1, duplicateC1]);
    final post = _makePost(circleIds: {'c1'});

    await _pumpSharingScreen(
      tester,
      store: store,
      post: post,
      initialCircle: duplicateC1,
    );
    expect(find.text('1/5 selected'), findsOneWidget);
    await _tapButton(tester, 'Save selected destinations');
    expect(store.shareCalls.single.circleIds, {'c1'});
  });

  testWidgets('preserves existing >5 and unavailable selections, blocks invalid save, and keeps Save for yourself working', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.addAll([
        for (var i = 1; i <= 5; i++) _makeCircle('c$i', 'Circle $i'),
      ]);
    final post = _makePost(
      isPublic: true,
      circleIds: {'c1', 'c2', 'c3', 'c4', 'c5', 'unavailable-c6'},
    );

    await _pumpSharingScreen(tester, store: store, post: post);
    expect(find.text('6/5 selected'), findsOneWidget);
    expect(
      find.textContaining('More than five circles are selected'),
      findsOneWidget,
    );

    await _scrollTo(
      tester,
      find.widgetWithText(FilledButton, 'Save selected destinations'),
    );
    final saveSelectedBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save selected destinations'),
    );
    expect(saveSelectedBtn.onPressed, isNull);

    await _tapButton(tester, 'Save selected destinations');
    expect(store.shareCalls, isEmpty);

    // Deselect one eligible circle -> 5/5 (4 visible + 1 unavailable preserved).
    await _scrollToTop(tester);
    await _tapCircle(tester, 'Circle 1');
    await _scrollToTop(tester);
    expect(find.text('5/5 selected'), findsOneWidget);
    await _scrollTo(
      tester,
      find.widgetWithText(FilledButton, 'Save selected destinations'),
    );
    final reenabledBtn = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save selected destinations'),
    );
    expect(reenabledBtn.onPressed, isNotNull);

    await _tapButton(tester, 'Save selected destinations');
    expect(store.shareCalls, hasLength(1));
    expect(store.shareCalls.single.publicly, isTrue);
    expect(store.shareCalls.single.circleIds, {
      'c2',
      'c3',
      'c4',
      'c5',
      'unavailable-c6',
    });

    // Re-open with >5 and use Save for yourself override.
    final storeOverride = SharingTestStore()
      ..circles.addAll([
        for (var i = 1; i <= 5; i++) _makeCircle('c$i', 'Circle $i'),
      ]);
    final overLimitPost = _makePost(
      isPublic: true,
      circleIds: {'c1', 'c2', 'c3', 'c4', 'c5', 'unavailable-c6'},
    );
    await _pumpSharingScreen(tester, store: storeOverride, post: overLimitPost);
    await _tapButton(tester, 'Save for yourself');
    expect(storeOverride.shareCalls, hasLength(1));
    expect(storeOverride.shareCalls.single.publicly, isFalse);
    expect(storeOverride.shareCalls.single.circleIds, isEmpty);
  });

  testWidgets('shows accurate summaries for all four audiences and distinguishes Save for yourself', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.add(_makeCircle('c1', 'Prayer Team'));
    final post = _makePost(isPublic: false);

    await _pumpSharingScreen(tester, store: store, post: post);

    // 1. Private
    expect(
      find.text(
        'After saving, this post will not appear in the public feed or any Circles.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Save for yourself ignores the selections above. After saving, this post will not appear in the public feed or any Circles.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Only you can see this'), findsNothing);

    // 2. Circle-only
    await _tapCircle(tester, 'Prayer Team');
    expect(
      find.text(
        'After saving, this post will be shared with 1 Circle and will not appear in the public feed.',
      ),
      findsOneWidget,
    );

    // 3. Public + Circles
    await tester.tap(find.widgetWithText(SwitchListTile, 'Post to everyone'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'After saving, this post will appear in the public feed and be shared with 1 Circle.',
      ),
      findsOneWidget,
    );

    // 4. Public only (never described as private)
    await _tapCircle(tester, 'Prayer Team');
    expect(
      find.text(
        'After saving, this post will appear in the public feed and will not be attached to any Circles.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Only you can see this'), findsNothing);
    expect(
      find.text(
        'After saving, this post will not appear in the public feed or any Circles.',
      ),
      findsNothing,
    );

    await _tapButton(tester, 'Save selected destinations');
    expect(store.shareCalls.single.publicly, isTrue);
    expect(store.shareCalls.single.circleIds, isEmpty);
  });

  testWidgets('cancel pops without writing and preserves post defaults', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.add(_makeCircle('c1', 'Prayer Team'));
    final post = _makePost(isPublic: false, circleIds: {'c1'});

    await _pumpSharingScreen(tester, store: store, post: post);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Post to everyone'));
    await tester.pumpAndSettle();
    await _tapCircle(tester, 'Prayer Team');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byType(SharingScreen), findsNothing);
    expect(store.shareCalls, isEmpty);
    expect(store.flushCalls, 0);
    expect(post.isPublic, isFalse);
    expect(post.circleIds, {'c1'});
  });

  testWidgets('failed save keeps screen open with error snackbar and draft preserved', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.add(_makeCircle('c1', 'Prayer Team'))
      ..nextFlushResult = false
      ..nextError = 'Save failed offline.';
    final post = _makePost(isPublic: false);

    await _pumpSharingScreen(tester, store: store, post: post);
    await _tapCircle(tester, 'Prayer Team');
    await _tapButton(tester, 'Save selected destinations');

    expect(find.byType(SharingScreen), findsOneWidget);
    expect(find.text('Save failed offline.'), findsOneWidget);
    expect(
      find.text(
        "Could not save (Save failed offline.). We couldn't confirm your changes. Please check your sharing settings and try again.",
      ),
      findsOneWidget,
    );
    expect(find.text('1/5 selected'), findsOneWidget);
    expect(store.flushCalls, 1);
  });

  testWidgets('failed public-to-private save communicates failure and keeps public post unchanged', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.add(_makeCircle('c1', 'Prayer Team'))
      ..nextFlushResult = false
      ..nextError = 'Server unavailable.';
    final post = _makePost(isPublic: true, circleIds: {'c1'});

    await _pumpSharingScreen(tester, store: store, post: post);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Post to everyone'));
    await tester.pumpAndSettle();
    await _tapCircle(tester, 'Prayer Team');
    expect(
      find.text(
        'After saving, this post will not appear in the public feed or any Circles.',
      ),
      findsOneWidget,
    );

    await _tapButton(tester, 'Save selected destinations');

    expect(find.byType(SharingScreen), findsOneWidget);
    expect(find.text('Server unavailable.'), findsOneWidget);
    expect(
      find.text(
        "Could not save (Server unavailable.). We couldn't confirm your changes. Please check your sharing settings and try again.",
      ),
      findsOneWidget,
    );
    expect(post.isPublic, isTrue);
    expect(post.circleIds, {'c1'});
    expect(store.flushCalls, 1);

    // Save for yourself override failing also keeps public post unchanged.
    await _tapButton(tester, 'Save for yourself');
    expect(find.byType(SharingScreen), findsOneWidget);
    expect(post.isPublic, isTrue);
    expect(post.circleIds, {'c1'});
    expect(store.flushCalls, 2);
  });

  testWidgets('reports unavailable and read-only selected counts and explains unchangeable over-limit selections without encouraging deletion', (
    tester,
  ) async {
    final storeWithMixedLocked = SharingTestStore()
      ..circles.addAll([
        _makeCircle('ro-1', 'ReadOnly One', canWrite: false),
        _makeCircle('rw-1', 'Writable One', canWrite: true),
        _makeCircle('non-member', 'NonMember Circle', isMember: false),
      ]);
    final mixedPost = _makePost(
      circleIds: {'ro-1', 'missing-1', 'non-member', 'rw-1'},
    );

    await _pumpSharingScreen(tester, store: storeWithMixedLocked, post: mixedPost);
    expect(find.text('4/5 selected'), findsOneWidget);
    expect(
      find.text(
        '3 selected Circles (2 unavailable, 1 read-only) cannot be changed here. Existing selections are preserved and still count toward the 5-Circle limit.',
      ),
      findsOneWidget,
    );

    // Over-limit (>5) where all 6 cannot be changed (4 unavailable + 2 read-only).
    final unfixableStore = SharingTestStore()
      ..circles.addAll([
        _makeCircle('ro-1', 'ReadOnly One', canWrite: false),
        _makeCircle('ro-2', 'ReadOnly Two', canWrite: false),
        _makeCircle('rw-1', 'Writable One', canWrite: true),
      ]);
    final unfixablePost = _makePost(
      isPublic: true,
      circleIds: {'ro-1', 'ro-2', 'u1', 'u2', 'u3', 'u4'},
    );

    await _pumpSharingScreen(tester, store: unfixableStore, post: unfixablePost);
    expect(find.text('6/5 selected'), findsOneWidget);
    expect(
      find.text(
        '6 selected Circles (4 unavailable, 2 read-only) cannot be changed here. Existing selections are preserved and still count toward the 5-Circle limit.',
      ),
      findsOneWidget,
    );
    const cannotReduceMessage =
        'More than five circles are selected, and 6 cannot be changed here, so this selection cannot be reduced to five or fewer to save selected destinations.';
    expect(find.text(cannotReduceMessage), findsOneWidget);
    expect(cannotReduceMessage.toLowerCase(), isNot(contains('delete')));

    // Writable unselected circle cannot be added; Save selected destinations is disabled.
    await _scrollTo(tester, find.widgetWithText(CheckboxListTile, 'Writable One'));
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'Writable One'),
          )
          .onChanged,
      isNull,
    );
    await _scrollTo(
      tester,
      find.widgetWithText(FilledButton, 'Save selected destinations'),
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Save selected destinations'),
          )
          .onPressed,
      isNull,
    );

    // Save for yourself override remains enabled and preserves privacy override.
    await _tapButton(tester, 'Save for yourself');
    expect(unfixableStore.shareCalls, hasLength(1));
    expect(unfixableStore.shareCalls.single.publicly, isFalse);
    expect(unfixableStore.shareCalls.single.circleIds, isEmpty);
  });

  testWidgets('narrow layout with enlarged text renders without overflow', (
    tester,
  ) async {
    final store = SharingTestStore()
      ..circles.addAll([
        for (var i = 1; i <= 6; i++) _makeCircle('c$i', 'Long Circle Name $i'),
      ]);
    final post = _makePost(
      isPublic: true,
      circleIds: {'c1', 'c2', 'c3', 'c4', 'c5'},
    );

    await _pumpSharingScreen(
      tester,
      store: store,
      post: post,
      surfaceSize: const Size(320, 640),
      textScale: 2.0,
    );

    expect(tester.takeException(), isNull);
    await _scrollTo(tester, find.text('5/5 selected'));
    expect(find.text('5/5 selected'), findsOneWidget);
    await _tapButton(tester, 'Save selected destinations');
    expect(tester.takeException(), isNull);
    expect(store.shareCalls, hasLength(1));
  });
}
