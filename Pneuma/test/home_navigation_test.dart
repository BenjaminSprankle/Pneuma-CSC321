import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/models/app_store.dart';
import 'package:prayer_app/screens/feed_screen.dart';
import 'package:prayer_app/screens/home_screen.dart';
import 'package:prayer_app/screens/post_screens.dart';
import 'package:prayer_app/widgets/notification_dot.dart';

import 'app_session_test.dart' as fixtures;

class NavigationStore extends fixtures.LoadedStore {
  NavigationStore() {
    now = DateTime.utc(2026, 10, 12, 18);
    homeActivity.ready = true;
    posts.addAll([
      Post(
          id: 'prayer',
          authorId: currentUserId,
          kind: PostKind.prayer,
          title: 'Prayer for my community',
          description: 'Sample prayer: support our friends this week.',
          createdAt: now.subtract(const Duration(days: 2)),
        )
        ..latestOtherCommentAt = now
        ..latestOtherCommentAuthorId = 'bob',
      Post(
        id: 'goal',
        authorId: currentUserId,
        kind: PostKind.goal,
        title: 'Read a chapter each day',
        description:
            'Sample goal: build a daily habit of reading and reflection.',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ]);
  }

  @override
  String? get error => null;
  @override
  bool get deletionPending => false;
  @override
  bool get deletingAccount => false;
  @override
  bool get canDeleteAccount => false;
}

Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('PNEUMA_CAPTURE_NAV')) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/navigation-preview/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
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

  for (final sample in [
    ('mobile', const Size(390, 844), Brightness.light, 1.0),
    ('small', const Size(320, 640), Brightness.light, 1.5),
    ('desktop-dark', const Size(1280, 900), Brightness.dark, 1.0),
  ]) {
    testWidgets(
      '${sample.$1}: bottom routes, center Goals, and right Inbox work',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = sample.$2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = NavigationStore();
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                fontFamily: 'D-DIN',
                colorScheme:
                    ColorScheme.fromSeed(
                      seedColor: const Color(0xff013a40),
                      brightness: sample.$3,
                    ).copyWith(
                      primary: sample.$3 == Brightness.dark
                          ? const Color(0xff50bf97)
                          : const Color(0xff013a40),
                      surface: sample.$3 == Brightness.dark
                          ? const Color(0xff0c1726)
                          : const Color(0xfff5fbf8),
                    ),
                textTheme: TextTheme(
                  headlineMedium: TextStyle(
                    fontFamily: 'D-DIN Condensed',
                    fontSize: 30,
                  ),
                ),
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(sample.$4)),
                child: child!,
              ),
              home: HomeScreen(
                user: fixtures.LocalUser('alice'),
                store: store,
                themeMode: sample.$3 == Brightness.dark
                    ? ThemeMode.dark
                    : ThemeMode.light,
                onThemeChanged: (_) {},
                onSignOut: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/branding/ruach-v094.png'),
            tester.element(find.byType(HomeScreen)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'initial Home');
        expect(find.text('INBOX'), findsOneWidget);
        final bar = find.byType(NavigationBar);
        expect(tester.getTopLeft(bar).dy, greaterThan(sample.$2.height - 120));
        final destinations = tester
            .widget<NavigationBar>(bar)
            .destinations
            .cast<NavigationDestination>();
        expect(destinations.map((item) => item.label), [
          'Circles',
          'Create',
          'Home',
          'Feed',
          'Account',
        ]);

        final prayers = find.byKey(const ValueKey('home-tab-prayers'));
        final goals = find.byKey(const ValueKey('home-tab-goals'));
        final inbox = find.byKey(const ValueKey('home-tab-inbox'));
        expect(
          tester.getCenter(prayers).dx,
          lessThan(tester.getCenter(goals).dx),
        );
        expect(
          tester.getCenter(goals).dx,
          lessThan(tester.getCenter(inbox).dx),
        );
        expect(
          find.descendant(of: goals, matching: find.byType(NotificationDot)),
          findsOneWidget,
        );

        await tester.tap(goals);
        await tester.pumpAndSettle();
        expect(find.text('GOALS'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Goals');
        expect(find.text('Read a chapter each day'), findsOneWidget);
        expect(find.text('Prayer for my community'), findsNothing);
        await capture(tester, boundary, '${sample.$1}-goals');
        final tabsY = tester.getCenter(goals).dy;
        await tester.ensureVisible(find.text('New goal'));
        await tester.tap(find.text('New goal'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<CreatePostScreen>(find.byType(CreatePostScreen)).kind,
          PostKind.goal,
        );
        Navigator.of(tester.element(find.byType(CreatePostScreen))).pop();
        await tester.pumpAndSettle();
        expect(tester.getCenter(goals).dy, tabsY);

        await tester.tap(prayers);
        await tester.pumpAndSettle();
        expect(find.text('PRAYERS'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Prayers');
        expect(find.text('Prayer for my community'), findsOneWidget);
        expect(find.text('Read a chapter each day'), findsNothing);

        await tester.tap(inbox);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Filter inbox'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Progress').last);
        await tester.pumpAndSettle();
        expect(find.text('Read a chapter each day'), findsOneWidget);
        expect(find.text('Prayer for my community'), findsNothing);

        for (final route in ['circles', 'create', 'account']) {
          await tester.tap(find.byKey(ValueKey('nav-$route')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'route $route');
          expect(
            find.text(switch (route) {
              'circles' => 'Create circle',
              'create' => 'Create prayer request',
              _ => 'Your account',
            }),
            findsOneWidget,
          );
        }
        await tester.tap(find.byKey(const ValueKey('nav-home')));
        await tester.pumpAndSettle();
        store.requestFeedTag('faith');
        await tester.pumpAndSettle();
        expect(find.byType(FeedPage), findsOneWidget);
        expect(tester.widget<NavigationBar>(bar).selectedIndex, 3);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        store.localSafety.dispose();
      },
    );
  }
}
