// SDK-interface doubles isolate disposal races without live Firebase access.
// ignore_for_file: subtype_of_sealed_class
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/app.dart';
import 'package:prayer_app/models/app_store.dart';
import 'package:prayer_app/models/community_safety.dart';
import 'package:prayer_app/screens/auth_screen.dart';
import 'package:prayer_app/screens/circles_screens.dart';
import 'package:prayer_app/widgets/screen_actions.dart';
import 'package:prayer_app/models/firebase_store.dart';
import 'package:prayer_app/models/live_history.dart';

import 'live_history_test.dart' as history_fixtures;

class LocalUser implements User {
  LocalUser(this.uid);
  @override
  final String uid;
  @override
  String get email => '$uid@example.test';
  @override
  String get displayName => 'Alice';
  @override
  bool get emailVerified => false;
  @override
  Future<IdTokenResult> getIdTokenResult([bool forceRefresh = false]) async =>
      throw StateError('No live Firebase token in this synthetic fixture.');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Credential implements UserCredential {
  Credential(this.user);
  @override
  final User user;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class LocalAuth implements FirebaseAuth {
  final changes = StreamController<User?>.broadcast();
  User? active;
  int creations = 0;
  String? loginPassword;
  void change(User? value) {
    active = value;
    changes.add(value);
  }

  @override
  User? get currentUser => active;
  @override
  Stream<User?> userChanges() => changes.stream;
  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    creations++;
    final user = LocalUser('created');
    change(user);
    return Credential(user);
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    loginPassword = password;
    throw FirebaseAuthException(code: 'invalid-credential');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class NoDatabase implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class VerifiedToken implements IdTokenResult {
  @override
  Map<String, dynamic> get claims => {'email_verified': true};
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class StartupUser extends LocalUser {
  StartupUser() : super('alice');
  int tokenReads = 0;
  @override
  Future<IdTokenResult> getIdTokenResult([bool forceRefresh = false]) async {
    tokenReads++;
    return VerifiedToken();
  }
}

class PendingDatabase implements FirebaseFirestore {
  final receipt = Completer<DocumentSnapshot<Map<String, dynamic>>>();
  int documentReads = 0;
  int collectionStarts = 0;
  @override
  DocumentReference<Map<String, dynamic>> doc(String path) {
    documentReads++;
    return PendingReceipt(this);
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    collectionStarts++;
    throw StateError('No collection may start after disposal.');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class PendingReceipt implements DocumentReference<Map<String, dynamic>> {
  PendingReceipt(this.db);
  final PendingDatabase db;
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      db.receipt.future;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class MissingReceipt implements DocumentSnapshot<Map<String, dynamic>> {
  @override
  bool get exists => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class LoadedStore extends AppStore {
  LoadedStore() : super(currentUserId: 'alice', name: 'Alice') {
    localSafety = CommunitySafety(db: NoDatabase(), userId: 'alice')
      ..ready = true;
  }
  late final CommunitySafety localSafety;
  @override
  CommunitySafety get safety => localSafety;
  @override
  bool get loading => false;
  @override
  bool get saving => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Finder field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);
void main() {
  for (final transition in ['signout', 'account', 'error']) {
    testWidgets('$transition removes the private route stack and dialog', (
      tester,
    ) async {
      final auth = LocalAuth();
      final store = LoadedStore();
      final group =
          Circle(
              id: 'private',
              name: 'Private fixture',
              adminId: 'alice',
              isPublic: false,
            )
            ..members.add('alice')
            ..messages.add(
              Comment(
                'alice',
                'PRIVATE SESSION ALPHA',
                DateTime(2026, 10, 6),
                id: 'm1',
              ),
            );
      store.circles.add(group);
      await tester.pumpWidget(PrayerApp(auth: auth));
      auth.change(LocalUser('alice'));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(VerificationScreen));
      unawaited(
        pushScreen<void>(
          context,
          (_) => CircleScreen(store: store, group: group),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('PRIVATE SESSION ALPHA'), findsOneWidget);
      final circleContext = tester.element(find.byType(CircleScreen));
      unawaited(
        pushScreen<void>(
          circleContext,
          (_) => const Scaffold(body: Text('PRIVATE PROFILE')),
        ),
      );
      await tester.pumpAndSettle();
      final top = tester.element(find.text('PRIVATE PROFILE'));
      unawaited(
        showDialog<void>(
          context: top,
          builder: (_) => const AlertDialog(content: Text('PRIVATE DIALOG')),
        ),
      );
      await tester.pumpAndSettle();
      if (transition == 'signout') {
        auth.change(null);
      } else if (transition == 'account') {
        auth.change(LocalUser('bob'));
      } else {
        auth.changes.addError(StateError('Auth unavailable'));
      }
      await tester.pumpAndSettle();
      for (final text in [
        'PRIVATE SESSION ALPHA',
        'PRIVATE PROFILE',
        'PRIVATE DIALOG',
      ]) {
        expect(find.text(text, skipOffstage: false), findsNothing);
      }
      expect(
        tester.state<NavigatorState>(find.byType(Navigator).first).canPop(),
        false,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await auth.changes.close();
      store.localSafety.dispose();
      store.dispose();
    });
  }
  testWidgets('same-user refresh preserves ordinary pushed navigation', (
    tester,
  ) async {
    final auth = LocalAuth();
    await tester.pumpWidget(PrayerApp(auth: auth));
    auth.change(LocalUser('alice'));
    await tester.pumpAndSettle();
    unawaited(
      pushScreen<void>(
        tester.element(find.byType(VerificationScreen)),
        (_) => const Scaffold(body: Text('OPEN ROUTE')),
      ),
    );
    await tester.pumpAndSettle();
    auth.change(LocalUser('alice'));
    await tester.pumpAndSettle();
    expect(find.text('OPEN ROUTE'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await auth.changes.close();
  });
  testWidgets('unfinished signup keeps fields and retries the same Auth user', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final auth = LocalAuth();
    await tester.pumpWidget(PrayerApp(auth: auth));
    auth.change(null);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Your name'), 'Alice');
    await tester.enterText(field('Email'), 'alice@example.test');
    await tester.enterText(field('Password'), 'abcdef1!');
    await tester.enterText(field('Confirm password'), 'abcdef1!');
    await tester.tap(find.byType(CheckboxListTile));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    // No Firebase app is configured: receipt delivery fails, as intended.
    // Account creation's user event must not destroy the retry form.
    expect(auth.creations, 1);
    expect(find.text('Finish signup'), findsOneWidget);
    expect(
      tester.widget<TextField>(field('Your name')).controller!.text,
      'Alice',
    );
    await tester.tap(find.text('Finish signup'));
    await tester.pumpAndSettle();
    expect(auth.creations, 1);
    expect(find.text('Finish signup'), findsOneWidget);
    auth.change(null); // External signout abandons the partial signup safely.
    await tester.pumpAndSettle();
    expect(find.text('Finish signup'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await auth.changes.close();
  });
  testWidgets('existing short passwords still reach login unchanged', (
    tester,
  ) async {
    final auth = LocalAuth();
    await tester.pumpWidget(PrayerApp(auth: auth));
    auth.change(null);
    await tester.pumpAndSettle();
    await tester.enterText(field('Email'), 'alice@example.test');
    await tester.enterText(field('Password'), 'old');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Log in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(auth.loginPassword, 'old');
    expect(find.text('The email or password is incorrect.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await auth.changes.close();
  });
  testWidgets(
    'Circle Load more adds 50 older messages above the current chat',
    (tester) async {
      final fixture = history_fixtures.Fixture();
      final store = LoadedStore();
      final group = Circle(
        id: 'private',
        name: 'Private fixture',
        adminId: 'alice',
        isPublic: false,
      )..members.add('alice');
      store.circles.add(group);
      group.messageHistory = LiveHistory(
        history_fixtures.TestQuery(fixture),
        onData: (docs) {
          group.messages
            ..clear()
            ..addAll(
              docs.map(
                (d) => Comment('alice', d.id, DateTime(2026, 10, 6), id: d.id),
              ),
            );
        },
        onChanged: store.notifyListeners,
        onError: (_) {},
        onSubscription: (_) {},
      );
      fixture.emit(50, 125);
      await tester.pumpWidget(
        MaterialApp(
          home: CircleScreen(store: store, group: group),
        ),
      );
      await tester.pumpAndSettle();
      expect(group.messages.length, 50);
      expect(group.messages.first.id, 'm075');
      await tester.scrollUntilVisible(
        find.widgetWithText(TextButton, 'Load more'),
        300,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 100,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Load more'));
      await tester.pump();
      fixture.emit(100, 125);
      await tester.pumpAndSettle();
      expect(group.messages.length, 100);
      expect(group.messages.first.id, 'm025');
      expect(group.messages.last.id, 'm124');
      group.messageHistory!.dispose();
      group.members.clear();
      group.messages.clear();
      store.notifyListeners();
      fixture.emit(
        100,
        125,
      ); // Revoked history cannot restore the prior messages.
      await tester.pumpAndSettle();
      expect(find.text('You are not a member of this group.'), findsOneWidget);
      expect(group.messages, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await fixture.close();
      store.localSafety.dispose();
      store.dispose();
    },
  );
  test(
    'store disposal clears retained Circle and private record references',
    () async {
      final store = FirebaseStore(
        user: LocalUser('alice'),
        database: NoDatabase(),
      );
      final group =
          Circle(
              id: 'private',
              name: 'Private fixture',
              adminId: 'alice',
              isPublic: false,
            )
            ..members.add('alice')
            ..messages.add(
              Comment('alice', 'PRIVATE', DateTime(2026), id: 'm1'),
            );
      group.messageContext.addAll(group.messages);
      group.replyTargets['m1'] = group.messages.first;
      group.pinnedMessage = group.messages.first;
      store.circles.add(group);
      store.safety.ready = true;
      store.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(store.safety.ready, false);
      expect(store.circles, isEmpty);
      expect(store.people, isEmpty);
      expect(group.messages, isEmpty);
      expect(group.messageContext, isEmpty);
      expect(group.replyTargets, isEmpty);
      expect(group.members, isEmpty);
      expect(group.pinnedMessage, isNull);
      expect(
        store.error,
        isNull,
      ); // Late initialization failure cannot revive state.
    },
  );
  test(
    'a delayed startup receipt cannot create resources after disposal',
    () async {
      final user = StartupUser();
      final db = PendingDatabase();
      final store = FirebaseStore(user: user, database: db);
      await Future<void>.delayed(Duration.zero);
      expect(db.documentReads, 1);
      store.dispose();
      db.receipt.complete(MissingReceipt());
      await Future<void>.delayed(Duration.zero);
      expect(user.tokenReads, 1);
      expect(db.collectionStarts, 0);
      expect(store.canDeleteAccount, false);
      expect(store.people, isEmpty);
      expect(store.error, isNull);
    },
  );
  test('disposed safety cannot install new watches', () async {
    final db = PendingDatabase();
    final safety = CommunitySafety(db: db, userId: 'alice');
    safety.dispose();
    await safety.start(moderator: false);
    expect(db.collectionStarts, 0);
    expect(safety.ready, false);
  });
}
