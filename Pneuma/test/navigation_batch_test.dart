import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/screens/home_screen.dart';
import 'package:prayer_app/widgets/pneuma_icons.dart';

import 'app_session_test.dart' as fixtures;
import 'home_navigation_test.dart' as nav_fixtures;

ThemeData _buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return ThemeData(
    fontFamily: 'D-DIN',
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xff013a40),
      brightness: brightness,
    ).copyWith(
      primary: dark ? const Color(0xff50bf97) : const Color(0xff013a40),
      surface: dark ? const Color(0xff0c1726) : const Color(0xfff5fbf8),
    ),
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
        fontFamily: 'D-DIN Condensed',
        fontSize: 30,
      ),
    ),
  );
}

Future<nav_fixtures.NavigationStore> _pumpHome(
  WidgetTester tester, {
  required Size size,
  required Brightness brightness,
  double textScale = 1.0,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final store = nav_fixtures.NavigationStore();
  await tester.pumpWidget(
    MaterialApp(
      theme: _buildTheme(brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: HomeScreen(
        user: fixtures.LocalUser('alice'),
        store: store,
        themeMode:
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        onThemeChanged: (_) {},
        onSignOut: () async {},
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
  return store;
}

void _expectNoHorizontalOverlap(List<Rect> rects, String groupName) {
  for (var i = 0; i < rects.length - 1; i++) {
    expect(
      rects[i].right,
      lessThanOrEqualTo(rects[i + 1].left + 0.5),
      reason: '$groupName item $i overlaps item ${i + 1}',
    );
  }
}

void _expectTextFits(WidgetTester tester, Finder finder, String label) {
  expect(finder, findsOneWidget, reason: 'Missing $label');
  final render = tester.renderObject(finder);
  expect(render.paintBounds.height, greaterThan(0), reason: 'Zero height $label');
  expect(render.paintBounds.width, greaterThan(0), reason: 'Zero width $label');
  final textWidget = tester.widget<Text>(finder);
  expect(textWidget.data, label);
}

int _occurrences(String haystack, String needle) {
  var count = 0;
  var start = 0;
  while (true) {
    final idx = haystack.indexOf(needle, start);
    if (idx < 0) break;
    count++;
    start = idx + needle.length;
  }
  return count;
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

  for (final scenario in [
    ('small-1.5x', const Size(320, 640), Brightness.light, 1.5),
    ('mobile', const Size(390, 844), Brightness.light, 1.0),
    ('tablet', const Size(768, 1024), Brightness.light, 1.0),
    ('desktop-dark', const Size(1280, 900), Brightness.dark, 1.0),
  ]) {
    testWidgets(
      '${scenario.$1}: visible Home and bottom nav labels render without clipping, overlap, or duplicate semantics',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          final store = await _pumpHome(
            tester,
            size: scenario.$2,
            brightness: scenario.$3,
            textScale: scenario.$4,
          );
          expect(tester.takeException(), isNull);

          // Home tabs: visible labels + icons below/inside bounds without overlap.
          const homeLabels = ['Prayers', 'Goals', 'Inbox'];
          const homeKeys = [
            'home-tab-prayers',
            'home-tab-goals',
            'home-tab-inbox',
          ];
          final homeRects = <Rect>[];
          for (var i = 0; i < homeLabels.length; i++) {
            final labelFinder = find.descendant(
              of: find.byKey(ValueKey(homeKeys[i])),
              matching: find.text(homeLabels[i]),
            );
            _expectTextFits(tester, labelFinder, homeLabels[i]);
            final labelRect = tester.getRect(labelFinder);
            final tabRect = tester.getRect(find.byKey(ValueKey(homeKeys[i])));
            expect(labelRect.top, greaterThanOrEqualTo(tabRect.top));
            expect(labelRect.bottom, lessThanOrEqualTo(tabRect.bottom + 0.5));
            expect(labelRect.left, greaterThanOrEqualTo(tabRect.left));
            expect(labelRect.right, lessThanOrEqualTo(tabRect.right + 0.5));
            homeRects.add(labelRect);

            // Check custom icon is still present above the label.
            final iconFinder = find.descendant(
              of: find.byKey(ValueKey(homeKeys[i])),
              matching: find.byType(Icon),
            );
            expect(iconFinder, findsOneWidget);
            expect(
              tester.getCenter(iconFinder).dy,
              lessThan(tester.getCenter(labelFinder).dy),
            );

            // No duplicate spoken label for the Home tab semantics node.
            final node = tester.getSemantics(find.byKey(ValueKey(homeKeys[i])));
            expect(
              _occurrences(node.label, homeLabels[i]),
              1,
              reason:
                  'Spoken label "${node.label}" duplicated ${homeLabels[i]}',
            );
          }
          _expectNoHorizontalOverlap(homeRects, 'Home tabs');

          // Bottom navigation bar: visible labels below custom icons without overlap.
          const navLabels = ['Circles', 'Create', 'Home', 'Feed', 'Account'];
          const navIcons = [
            PneumaIcons.circles,
            PneumaIcons.create,
            PneumaIcons.home,
            PneumaIcons.feed,
            PneumaIcons.account,
          ];
          final navRects = <Rect>[];
          final bar = find.byType(NavigationBar);
          final barRect = tester.getRect(bar);
          for (var i = 0; i < navLabels.length; i++) {
            final destFinder = find.byKey(
              ValueKey('nav-${navLabels[i].toLowerCase()}'),
            );
            final labelFinder = find.descendant(
              of: bar,
              matching: find.text(navLabels[i]),
            );
            _expectTextFits(tester, labelFinder, navLabels[i]);
            final labelRect = tester.getRect(labelFinder);
            expect(labelRect.bottom, lessThanOrEqualTo(barRect.bottom + 0.5));
            navRects.add(labelRect);

            final iconFinder = find.descendant(
              of: destFinder,
              matching: find.byIcon(navIcons[i]),
            );
            expect(iconFinder, findsOneWidget);
            expect(
              tester.getCenter(iconFinder).dy,
              lessThan(tester.getCenter(labelFinder).dy),
            );

            final destNode = tester.getSemantics(destFinder);
            expect(
              _occurrences(destNode.label, navLabels[i]),
              1,
              reason:
                  'Bottom nav spoken label "${destNode.label}" duplicated ${navLabels[i]}',
            );
          }
          _expectNoHorizontalOverlap(navRects, 'Bottom nav');

          await tester.pumpWidget(const SizedBox());
          store.localSafety.dispose();
        } finally {
          semantics.dispose();
        }
      },
    );
  }

  testWidgets('Home tabs and bottom nav respect system text scaling and keyboard focus', (
    tester,
  ) async {
    final store1 = await _pumpHome(
      tester,
      size: const Size(390, 844),
      brightness: Brightness.light,
      textScale: 1.0,
    );
    final normalHeight = tester.getSize(find.text('Goals')).height;
    await tester.pumpWidget(const SizedBox());
    store1.localSafety.dispose();

    final store2 = await _pumpHome(
      tester,
      size: const Size(390, 844),
      brightness: Brightness.light,
      textScale: 1.5,
    );
    final scaledHeight = tester.getSize(find.text('Goals')).height;
    expect(scaledHeight, greaterThan(normalHeight));

    final inkWell = tester.widget<InkWell>(
      find.byKey(const ValueKey('home-tab-goals')),
    );
    expect(inkWell.canRequestFocus, isTrue);

    final prayersChild = tester.element(
      find.descendant(
        of: find.byKey(const ValueKey('home-tab-prayers')),
        matching: find.byType(Column),
      ),
    );
    Focus.of(prayersChild).requestFocus();
    await tester.pump();
    expect(Focus.of(prayersChild).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('PRAYERS'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    store2.localSafety.dispose();
  });
}
