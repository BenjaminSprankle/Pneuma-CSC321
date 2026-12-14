// Every saved change goes through Firestore using the shared app models.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../config/user_messages.dart';
import 'app_store.dart';
import 'account_deletion.dart';
import 'community_safety.dart';
import 'post_deletion.dart';
import 'circle_membership.dart';
import 'comment_page.dart';
import 'own_comment_page.dart';
import 'feed_preferences.dart';
import 'feed_search.dart';
import 'home_activity.dart';
import 'notification_preferences.dart';
import 'live_history.dart';

typedef Data = Map<String, dynamic>;

class FirebaseStore extends AppStore {
  FirebaseStore({required User user, FirebaseFirestore? database})
    : _user = user,
      db = database ?? FirebaseFirestore.instance,
      super(name: user.displayName ?? 'Member', currentUserId: user.uid) {
    safety.addListener(_safetyChanged);
    _start();
  }
  final User _user;
  final FirebaseFirestore db;
  @override
  late final CommunitySafety safety = CommunitySafety(
    db: db,
    userId: currentUserId,
  );
  void _safetyChanged() {
    _changed();
  }

  static const _postWatches = [
    'comments',
    'likes',
    'updates',
    'checkIns',
    'comment-head',
  ];
  final Map<String, StreamSubscription<dynamic>> _subscriptions = {};
  final Map<String, LiveHistory> _histories = {};
  final Map<String, String> _blockedNames = {};
  final Map<String, Map<String, Data>> _buckets = {};
  Future<void> _writes = Future.value();
  // Initial empty snapshots must not discard objects whose first save is pending.
  final Set<String> _newCircles = {};
  final Set<String> _publishingPosts = {};
  final Set<String> _joinedCircleIds = {};
  final Map<CommentPage, String> _commentPages = {};
  final Set<String> _pendingFeedSkips = {};
  final Set<String> _expiringPrayers = {};
  final Set<String> _following = {};
  final Set<String> _countingComments = {};
  final Map<String, String> _pinTargets = {};
  final Map<String, int> _contextGenerations = {};
  final Map<String, Completer<void>> _contextPending = {};
  bool _feedFeedbackAvailable = false;
  static const feedPageSize = 10;
  final Map<int, DocumentSnapshot<Data>> _feedCursors = {};
  final Map<int, bool> _feedRemaining = {};
  final Map<int, int> _feedSourcePages = {};
  final Map<String, Completer<void>> _feedPending = {};
  List<List<String>?> _feedSources = [null];
  bool _feedFriendsOnly = false;
  String? _feedTag;
  int _feedGeneration = 0;
  final Map<String, (DateTime, int)> _tagCounts = {};
  final Map<String, Future<int?>> _tagCountRequests = {};
  final Map<String, Future<List<HashtagSuggestion>>> _tagSuggestions = {};
  bool _loadingMoreFeed = false;
  bool _hasMoreFeed = true;
  String? _feedLoadError;
  @override
  bool get loadingMoreFeed => _loadingMoreFeed;
  @override
  bool get hasMoreFeed => _hasMoreFeed;
  @override
  String? get feedLoadError => _feedLoadError;
  bool _membershipLoaded = false;
  Future<DocumentSnapshot<Data>>? _membershipRefresh;
  Timer? _clock;
  bool _closed = false;
  bool _loading = true;
  int _pending = 0;
  String? _error;
  bool _writeFailed = false;
  bool _canDeleteAccount = false;
  bool _deletionPending = false;
  bool _deletingAccount = false;
  String? _deletionProgress;
  @override
  bool get canDeleteAccount => _canDeleteAccount;
  @override
  bool get deletionPending => _deletionPending;
  @override
  bool get deletingAccount => _deletingAccount;
  @override
  String? get deletionProgress => _deletionProgress;
  @override
  bool get loading => _loading;
  @override
  bool get saving => _pending > 0;
  @override
  String? get error => _error;
  @override
  String nextId() => db.collection('posts').doc().id;
  @override
  CommentPage openComments(Post post) {
    _refreshCommentCount(post);
    late final CommentPage page;
    page = CommentPage(
      db.collection('posts/${post.id}/comments'),
      onDispose: () => _commentPages.remove(page),
    );
    _commentPages[page] = post.id;
    if (_closed ||
        _deletionPending ||
        post.deleting ||
        post.moderated ||
        !posts.contains(post)) {
      page.close('Comments are unavailable.');
    }
    return page;
  }

  // Resolve authors outside the bounded discovery list as their cards are displayed.
  @override
  Person person(String id) {
    if (safety.hides(id)) return Person(id, 'Hidden member');
    if (people.containsKey(id)) return people[id]!;
    if (_deletionPending || _deletingAccount) return super.person(id);
    final key = 'person/$id';
    if (!_subscriptions.containsKey(key)) {
      _subscriptions[key] = db.doc('profiles/$id').snapshots().listen((s) {
        if (_closed || !s.exists) return;
        final d = s.data()!;
        people[id] = Person.fromProfile(id, d);
        _changed();
      }, onError: _failed);
    }
    return super.person(id);
  }

  // Block management can show a name without revealing a hidden profile.
  @override
  String blockedMemberName(String id) {
    if (!safety.blocked.contains(id)) return 'Blocked member';
    final key = 'blocked-name/$id';
    if (!_closed &&
        !_deletionPending &&
        !_deletingAccount &&
        !_subscriptions.containsKey(key)) {
      _subscriptions[key] = db
          .doc('profiles/$id')
          .snapshots()
          .listen(
            (s) {
              if (_closed) return;
              _blockedNames[id] =
                  s.data()?['name'] as String? ?? 'Deleted member';
              _changed();
            },
            onError: (_) {
              if (_closed) return;
              _blockedNames[id] = 'Blocked member';
              _changed();
            },
          );
    }
    return _blockedNames[id] ?? people[id]?.name ?? 'Loading name…';
  }

  DocumentReference<Data> get _membership =>
      db.doc('memberships/$currentUserId');

  // Waiting screens use this to avoid claiming success before the server accepts it.
  @override
  Future<bool> flush() async {
    await _writes;
    return !_writeFailed;
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  void _failed(Object error) {
    if (_closed || _deletionPending || _deletingAccount) return;
    _error = dataErrorMessage(error);
    _changed();
  }

  // Serialize writes so a quick follow-up action cannot overtake creation.
  // Saved records change through server snapshots, rather than optimistic success.
  void _save(Future<void> Function() action, {void Function()? rollback}) {
    if (_closed) return;
    if (_deletingAccount || _deletionPending) {
      _writeFailed = true;
      _error = 'Account deletion has started. Finish deleting your account.';
      _changed();
      return;
    }
    if (_pending == 0) _writeFailed = false;
    _pending++;
    _error = null;
    _changed();
    _writes = _writes
        .then((_) async {
          if (_closed) return;
          try {
            await action();
          } catch (error) {
            if (_closed) return;
            rollback?.call();
            _writeFailed = true;
            _failed(error);
          }
        })
        .whenComplete(() {
          _pending--;
          _changed();
        });
  }

  Future<void> _start() async {
    try {
      // Reloading a verified user can precede the refreshed verification claim.
      // Wait for a fresh token before the first protected Firestore request.
      final token = await _user.getIdTokenResult();
      if (_closed) return;
      if (token.claims?['email_verified'] != true) {
        await _user.getIdToken(true);
      }
      if (_closed) return;
      // Older published rules deny this path. Keep deletion unavailable until
      // the reviewed cleanup permissions have been deployed.
      try {
        final receipt = await db
            .doc('accountDeletions/$currentUserId')
            .get(const GetOptions(source: Source.server));
        if (_closed) return;
        _canDeleteAccount = true;
        _deletionPending = receipt.exists;
        if (_deletionPending) return;
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied') rethrow;
      }
      if (_closed) return;
      final freshToken = await _user.getIdTokenResult();
      if (_closed) return;
      await safety.start(moderator: freshToken.claims?['moderator'] == true);
      if (_closed) return;
      final profileRef = db.doc('profiles/$currentUserId');
      final savedProfile = await profileRef.get();
      if (_closed) return;
      if (!savedProfile.exists) {
        if (contentError(profile.name) != null) profile.name = 'Member';
        await profileRef.set({
          'name': profile.name,
          'bio': '',
          'avatar': 0,
          'avatarCharacter': profile.avatarCharacter,
          'avatarColor': profile.avatarColor,
        });
      }
      if (_closed) return;
      await _deduplicateMembership();
      if (_closed) return;
      _watch('profiles', db.collection('profiles').limit(100), (docs) {
        for (final doc in docs) {
          final d = doc.data();
          final person = doc.id == currentUserId
              ? profile
              : people[doc.id] ?? Person(doc.id, d['name']);
          person.updateProfile(d);
          people[doc.id] = person;
        }
      });
      _watch(
        'own-profile',
        db
            .collection('profiles')
            .where(FieldPath.documentId, isEqualTo: currentUserId),
        (docs) {
          if (docs.isEmpty) return;
          final d = docs.first.data();
          profile.updateProfile(d);
        },
      );
      _postQuery(
        'own-posts',
        db.collection('posts').where('authorId', isEqualTo: currentUserId),
      );
      _watch(
        'notification-preferences',
        db.collection('users/$currentUserId/notifications'),
        (docs) {
          notifications.rules
            ..clear()
            ..addAll({
              for (final doc in docs)
                doc.id: NotificationRule.fromData(doc.data()),
            });
        },
      );
      _watch(
        'appearance',
        db
            .collection('users/$currentUserId/preferences')
            .where(FieldPath.documentId, isEqualTo: 'appearance'),
        (docs) {
          darkMode = docs.isEmpty
              ? false
              : docs.first.data()['darkMode'] == true;
        },
      );
      _watch(
        'activity-reads',
        db.collection('users/$currentUserId/activityReads'),
        (docs) {
          homeActivity.reads
            ..clear()
            ..addAll({
              for (final doc in docs)
                if (doc.data()['at'] is Timestamp)
                  doc.id: _date(doc.data()['at']),
            });
          homeActivity.requestVersions
            ..clear()
            ..addAll({
              for (final doc in docs)
                if (doc.data()['version'] is String)
                  doc.id: doc.data()['version'] as String,
            });
          homeActivity.ready = true;
        },
      );
      _watch(
        'prayer-follows',
        db.collection('users/$currentUserId/prayerFollows'),
        (docs) {
          homeActivity.follows
            ..clear()
            ..addAll({
              for (final doc in docs)
                doc.id: PrayerFollow(
                  since: _date(doc.data()['since']),
                  ignored: doc.data()['ignored'] == true,
                ),
            });
          _syncFollowedPosts();
        },
      );
      await loadMoreFeed();
      _circleQuery(
        'public-circles',
        db.collection('circles').where('isPublic', isEqualTo: true).limit(100),
      );
      _circleQuery(
        'my-circles',
        db
            .collection('circles')
            .where('memberIds', arrayContains: currentUserId),
      );
      _subscriptions['memberships'] = _membership.snapshots().listen((
        snapshot,
      ) {
        final ids = List<String>.from(snapshot.data()?['circleIds'] ?? []);
        _applyMemberships(ids);
      }, onError: _failed);
      _watch(
        'friendships',
        db
            .collection('friendships')
            .where('participantIds', arrayContains: currentUserId),
        (docs) {
          friends.clear();
          incomingFriends.clear();
          outgoingFriends.clear();
          friendRequestVersions.clear();
          for (final doc in docs) {
            final d = doc.data();
            final other = d['fromId'] == currentUserId
                ? d['toId']
                : d['fromId'];
            if (d['status'] == 'accepted') {
              friends.add(other);
            } else if (d['toId'] == currentUserId) {
              incomingFriends.add(other);
              friendRequestVersions[other] =
                  '${doc.id}-${d['createdAt'] is Timestamp ? (d['createdAt'] as Timestamp).microsecondsSinceEpoch : 'legacy'}';
            } else {
              outgoingFriends.add(other);
            }
          }
          if (_feedFriendsOnly) {
            unawaited(_configureFeed(friendsOnly: true, tag: _feedTag));
          }
        },
      );
      _watch(
        'incoming-invites',
        db.collection('circleInvites').where('toId', isEqualTo: currentUserId),
        (docs) {
          invites.clear();
          for (final doc in docs) {
            final d = doc.data();
            invites.add(
              Invite(
                d['circleId'],
                d['fromId'],
                version:
                    '${doc.id}-${d['createdAt'] is Timestamp ? (d['createdAt'] as Timestamp).microsecondsSinceEpoch : 'legacy'}',
              ),
            );
            final id = d['circleId'] as String;
            final key = 'invited-circle/$id';
            if (!_subscriptions.containsKey(key)) {
              _subscriptions[key] = db.doc('circles/$id').snapshots().listen((
                s,
              ) {
                if (_closed || !_subscriptions.containsKey(key)) return;
                _buckets[key] = s.exists ? {s.id: s.data()!} : {};
                _mergeCircles();
                _changed();
              }, onError: (Object error) => _watchFailed(key, error));
            }
          }
          final liveIds = invites.map((i) => i.circleId).toSet();
          _cancelWatches(
            (key) =>
                key.startsWith('invited-circle/') &&
                !liveIds.contains(key.substring(15)),
            clearBuckets: true,
          );
          _mergeCircles();
        },
      );
      _watch(
        'outgoing-invites',
        db
            .collection('circleInvites')
            .where('fromId', isEqualTo: currentUserId),
        (docs) {
          sentCircleInvites.clear();
          for (final doc in docs) {
            final d = doc.data();
            sentCircleInvites
                .putIfAbsent(d['circleId'], () => {})
                .add(d['toId']);
          }
        },
      );
      _watch('interests', db.collection('users/$currentUserId/likes'), (docs) {
        feedPreferences.likes.clear();
        for (final doc in docs) {
          feedPreferences.likes[doc.id] = List<String>.from(doc.data()['tags']);
          _ensurePrayerFollow(doc.id);
        }
      });
      // Scan historical comments once, in bounded pages. New comments follow
      // immediately; later logins do not reread the complete comment history.
      final migrated = db.doc(
        'users/$currentUserId/activityReads/follows-migrated',
      );
      if (!(await migrated.get()).exists) {
        final comments = db
            .collectionGroup('comments')
            .where('authorId', isEqualTo: currentUserId)
            .orderBy(FieldPath.documentId);
        QueryDocumentSnapshot<Data>? last;
        final followed = <String>{};
        while (!_closed) {
          final page =
              await (last == null
                      ? comments
                      : comments.startAfterDocument(last))
                  .limit(100)
                  .get();
          for (final comment in page.docs) {
            final parent = comment.reference.parent.parent;
            if (parent != null && followed.add(parent.id)) {
              await _ensurePrayerFollow(parent.id);
            }
          }
          if (page.docs.length < 100) break;
          last = page.docs.last;
        }
        if (!_closed) await migrated.set({'at': FieldValue.serverTimestamp()});
      }
      // Existing deployed rules may not support feedback yet. Keep posting and
      // liking usable until the new rules are published, without denied writes.
      final feedback = db.collection('users/$currentUserId/feedFeedback');
      try {
        await feedback.limit(1).get(const GetOptions(source: Source.server));
        if (_closed) return;
        _feedFeedbackAvailable = true;
        _watch('feed-feedback', feedback, (docs) {
          feedPreferences.feedback
            ..clear()
            ..addAll({
              for (final doc in docs) doc.id: FeedFeedback.fromData(doc.data()),
            });
        });
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied') rethrow;
      }
      // Real elapsed time drives missed days; it never grants a successful check-in.
      if (_closed) return;
      _clock = Timer.periodic(const Duration(minutes: 1), (_) {
        now = DateTime.now();
        for (final post in posts) {
          post.settleMisses(now);
        }
        _cleanupExpiredPrayers();
        _changed();
      });
    } catch (error) {
      _failed(error);
    } finally {
      _loading = false;
      _changed();
    }
  }

  @override
  Future<void> deleteAccount(String password) async {
    if (_closed || _deletingAccount) return;
    if (!_canDeleteAccount) {
      throw StateError('Account deletion is not available yet.');
    }
    _deletingAccount = true;
    _error = null;
    _deletionProgress = 'Waiting for saved changes…';
    _changed();
    try {
      await _writes;
      if (_writeFailed && !_deletionPending) {
        throw StateError('A previous change failed. Reload before deleting.');
      }
      await AccountDeletion(db: db, user: _user).run(
        password,
        onStarted: () async {
          _deletionPending = true;
          _clock?.cancel();
          for (final page in _commentPages.keys) {
            page.close('Account deletion has started.');
          }
          for (final pending in _contextPending.values) {
            if (!pending.isCompleted) pending.complete();
          }
          _contextPending.clear();
          final subscriptions = _subscriptions.values.toList();
          _subscriptions.clear();
          await Future.wait(
            subscriptions.map((subscription) => subscription.cancel()),
          );
          _changed();
        },
        onProgress: (message) {
          _deletionProgress = message;
          _changed();
        },
      );
    } catch (error) {
      // An acknowledged receipt may outlive a dropped connection. Never
      // restore normal app use without a server check after a failed attempt.
      try {
        final receipt = await db
            .doc('accountDeletions/$currentUserId')
            .get(const GetOptions(source: Source.server));
        _deletionPending = receipt.exists;
      } catch (_) {
        _deletionPending = true;
      }
      final passwordError =
          error is FirebaseAuthException &&
          [
            'wrong-password',
            'invalid-credential',
            'invalid-login-credentials',
          ].contains(error.code);
      _error = passwordError
          ? 'Your password was not accepted. Try again.'
          : _deletionPending
          ? 'Deletion stopped. Some data may already be deleted. Re-enter your password to finish.'
          : 'Unable to start deletion. Check your connection and try again.';
      rethrow;
    } finally {
      _deletingAccount = false;
      _deletionProgress = null;
      _changed();
    }
  }

  void _cancelWatches(
    bool Function(String) remove, {
    bool clearBuckets = false,
  }) {
    for (final key in _subscriptions.keys.where(remove).toList()) {
      _histories.remove(key)?.dispose();
      _subscriptions.remove(key)?.cancel();
      if (clearBuckets) _buckets.remove(key);
    }
  }

  void _watch(
    String key,
    Query<Data> query,
    void Function(List<QueryDocumentSnapshot<Data>>) apply,
  ) {
    if (_closed) return;
    _subscriptions[key] = query.snapshots(includeMetadataChanges: true).listen((
      snapshot,
    ) {
      if (_closed ||
          !_subscriptions.containsKey(key) ||
          snapshot.metadata.hasPendingWrites) {
        return;
      }
      try {
        apply(snapshot.docs);
        _changed();
      } catch (error) {
        _failed(error);
      }
    }, onError: (Object error) => _watchFailed(key, error));
  }

  LiveHistory _watchHistory(
    String key,
    Query<Data> query,
    void Function(List<QueryDocumentSnapshot<Data>>) apply,
  ) {
    late final LiveHistory history;
    history = LiveHistory(
      query,
      onData: (docs) {
        if (!_closed && identical(_histories[key], history)) apply(docs);
      },
      onChanged: _changed,
      onError: (error) => _watchFailed(key, error),
      onSubscription: (subscription) => _subscriptions[key] = subscription,
    );
    _histories[key] = history;
    return history;
  }

  Future<void> _watchFailed(String key, Object error) async {
    if (_closed || !_subscriptions.containsKey(key)) return;
    if (error is FirebaseException &&
        error.code == 'permission-denied' &&
        key.startsWith('invited-circle/')) {
      // Invitation and Circle watch events can arrive in either order. A
      // denied Circle is unavailable; discard its cached invitation immediately.
      final id = key.substring(15);
      _subscriptions.remove(key)?.cancel();
      _buckets.remove(key);
      invites.removeWhere((invite) => invite.circleId == id);
      _mergeCircles();
      _changed();
      return;
    }
    // A removed member can receive a permission denial before the membership
    // listener's next event. Reconcile the server index before reporting an error.
    if (error is FirebaseException &&
        error.code == 'permission-denied' &&
        [
          'chat/',
          'circle-posts/',
          'comments/',
          'comment-head/',
          'likes/',
          'updates/',
          'checkIns/',
        ].any(key.startsWith)) {
      final refresh = _membershipRefresh ??= _membership.get(
        const GetOptions(source: Source.server),
      );
      try {
        final snapshot = await refresh;
        if (_closed) return;
        _applyMemberships(
          List<String>.from(snapshot.data()?['circleIds'] ?? []),
        );
      } catch (_) {
        // A real connection/index failure should still be reported below.
      } finally {
        if (_membershipRefresh == refresh) _membershipRefresh = null;
      }
    }
    if (!_closed && _subscriptions.containsKey(key)) {
      _failed(error);
    }
  }

  void _applyMemberships(List<String> ids) {
    _membershipLoaded = true;
    _joinedCircleIds
      ..clear()
      ..addAll(ids);
    _cancelWatches(
      (key) =>
          key.startsWith('circle-posts/') && !ids.contains(key.substring(13)),
      clearBuckets: true,
    );
    for (final id in ids) {
      if (!_subscriptions.containsKey('circle-posts/$id')) {
        _postQuery(
          'circle-posts/$id',
          db.collection('posts').where('circleIds', arrayContains: id),
        );
      }
    }
    _mergeCircles();
    _syncFollowedPosts();
    _changed();
  }

  void _postQuery(String key, Query<Data> query) => _watch(key, query, (docs) {
    _buckets[key] = {for (final d in docs) d.id: d.data()};
    _mergePosts();
  });

  @override
  Future<void> configureFeed({required bool friendsOnly, String? tag}) =>
      _configureFeed(friendsOnly: friendsOnly, tag: tag);

  Future<void> _configureFeed({required bool friendsOnly, String? tag}) async {
    tag = tag == null ? null : normalizeHashtag(tag);
    if (tag == '') tag = null;
    final ids = friends.where((id) => !safety.hides(id)).toList()..sort();
    final currentIds = _feedSources.expand((source) => source ?? <String>[]);
    if (_feedFriendsOnly == friendsOnly &&
        _feedTag == tag &&
        (!friendsOnly ||
            (currentIds.length == ids.length &&
                currentIds.toSet().containsAll(ids)))) {
      return;
    }
    final generation = ++_feedGeneration;
    _feedFriendsOnly = friendsOnly;
    _feedTag = tag;
    _feedSources = friendsOnly
        ? [
            for (var i = 0; i < ids.length; i += 30)
              ids.sublist(i, (i + 30).clamp(0, ids.length)),
          ]
        : [null];
    _feedCursors.clear();
    _feedRemaining.clear();
    _feedSourcePages.clear();
    _loadingMoreFeed = false;
    _feedLoadError = null;
    final keys = _subscriptions.keys
        .where((key) => key.startsWith('public-feed-'))
        .toList();
    for (final key in keys) {
      _buckets.remove(key);
      final pending = _feedPending.remove(key);
      if (pending != null && !pending.isCompleted) pending.complete();
      await _subscriptions.remove(key)?.cancel();
      if (generation != _feedGeneration || _closed) return;
    }
    _hasMoreFeed = _feedSources.isNotEmpty;
    _mergePosts();
    _changed();
    await loadMoreFeed();
  }

  @override
  Future<void> loadMoreFeed() async {
    if (_closed || _deletionPending || _loadingMoreFeed || !_hasMoreFeed) {
      return;
    }
    _loadingMoreFeed = true;
    _feedLoadError = null;
    _changed();
    final generation = _feedGeneration;
    try {
      await Future.wait([
        for (var source = 0; source < _feedSources.length; source++)
          if (_feedRemaining[source] != false)
            _loadFeedSource(source, _feedSourcePages[source] ?? 0, generation),
      ]);
    } catch (error) {
      if (generation == _feedGeneration) {
        _feedLoadError ??= dataErrorMessage(error);
      }
    } finally {
      if (generation == _feedGeneration && !_closed) {
        _hasMoreFeed =
            _feedSources.isNotEmpty &&
            List.generate(
              _feedSources.length,
              (i) => _feedRemaining[i] != false,
            ).any((more) => more);
        _loadingMoreFeed = false;
        _changed();
      }
    }
  }

  Future<void> _loadFeedSource(int source, int page, int generation) async {
    final ready = Completer<void>();
    final key = 'public-feed-$generation-$source-$page-posts';
    _feedPending[key] = ready;
    var query = db.collection('posts').where('isPublic', isEqualTo: true);
    final authors = _feedSources[source];
    if (authors != null) query = query.where('authorId', whereIn: authors);
    if (_feedTag != null) {
      query = query.where(FieldPath(['tags', _feedTag!]), isEqualTo: true);
    }
    // Tag keys are dynamic. Equality indexes serve these queries without a
    // different composite index for every hashtag. Rank each loaded batch.
    query = authors == null && _feedTag == null
        ? query
              .orderBy('createdAt', descending: true)
              .orderBy(FieldPath.documentId, descending: true)
        : query.orderBy(FieldPath.documentId);
    query = query.limit(feedPageSize);
    if (_feedCursors[source] != null) {
      query = query.startAfterDocument(_feedCursors[source]!);
    }
    _subscriptions[key] = query
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (_closed ||
                generation != _feedGeneration ||
                snapshot.metadata.hasPendingWrites ||
                snapshot.metadata.isFromCache) {
              return;
            }
            _buckets[key] = {
              for (final doc in snapshot.docs) doc.id: doc.data(),
            };
            if (!ready.isCompleted) {
              final last = snapshot.docs.lastOrNull;
              if (last != null) _feedCursors[source] = last;
              _feedRemaining[source] = snapshot.docs.length == feedPageSize;
              _feedSourcePages[source] = page + 1;
              ready.complete();
            }
            _mergePosts();
            _changed();
          },
          onError: (Object error) {
            if (generation != _feedGeneration) return;
            _feedLoadError = dataErrorMessage(error);
            if (!ready.isCompleted) {
              _subscriptions.remove(key)?.cancel();
              ready.completeError(error);
            }
            _changed();
          },
        );
    try {
      await ready.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      if (!ready.isCompleted) _subscriptions.remove(key)?.cancel();
      rethrow;
    } finally {
      if (_feedPending[key] == ready) _feedPending.remove(key);
    }
  }

  Future<T> _coalesce<T>(
    Map<String, Future<T>> requests,
    String key,
    Future<T> Function() fetch,
  ) async {
    final pending = requests[key];
    if (pending != null) return pending;
    final request = requests[key] = fetch();
    try {
      return await request;
    } finally {
      requests.remove(key);
    }
  }

  Future<int?> _publicTagCount(String tag) async {
    final saved = _tagCounts[tag];
    if (saved != null && DateTime.now().difference(saved.$1).inSeconds < 60) {
      return saved.$2;
    }
    return _coalesce(_tagCountRequests, tag, () => _fetchPublicTagCount(tag));
  }

  Future<int?> _fetchPublicTagCount(String tag) async {
    try {
      final result = await db
          .collection('posts')
          .where('isPublic', isEqualTo: true)
          .where(FieldPath(['tags', tag]), isEqualTo: true)
          .count()
          .get();
      final count = result.count;
      if (count != null) _tagCounts[tag] = (DateTime.now(), count);
      return count;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<HashtagSuggestion>> suggestHashtags(String prefix) async {
    prefix = normalizeHashtag(prefix);
    if (_closed ||
        !safety.ready ||
        prefix.length > 64 ||
        contentError(prefix) != null) {
      return [];
    }
    return _coalesce(
      _tagSuggestions,
      prefix,
      () => _fetchHashtagSuggestions(prefix),
    );
  }

  Future<List<HashtagSuggestion>> _fetchHashtagSuggestions(
    String prefix,
  ) async {
    final tags = <String>{};
    if (catalogueHashtag(prefix)) tags.add(prefix);
    try {
      var query = db.collection('hashtags').orderBy('name').limit(8);
      if (prefix.isNotEmpty) {
        query = query.startAt([prefix]).endAt(['$prefix\uf8ff']);
      }
      final results = await query.get();
      tags.addAll(
        results.docs
            .map((doc) => doc.data()['name'])
            .whereType<String>()
            .where((tag) => catalogueHashtag(tag) && contentError(tag) == null),
      );
    } catch (_) {
      // Existing public tags still work before the catalogue rules publish.
    }
    for (final post in publicPosts) {
      tags.addAll(
        post.tags.where(
          (tag) => tag.startsWith(prefix) && catalogueHashtag(tag),
        ),
      );
    }
    final ordered = tags.toList()..sort();
    // Keep an exact typed tag available, including brand-new tags with zero posts.
    if (tags.contains(prefix)) {
      ordered.remove(prefix);
      ordered.insert(0, prefix);
    }
    return Future.wait(
      ordered
          .take(6)
          .map(
            (tag) async => HashtagSuggestion(tag, await _publicTagCount(tag)),
          ),
    );
  }

  Future<void> _publishHashtags(Post post) async {
    final tags = post.tags.where(catalogueHashtag).toList();
    if (tags.isEmpty) return;
    final batch = db.batch();
    for (final tag in tags) {
      batch.set(db.doc('hashtags/$tag'), {
        'name': tag,
        'sourcePostId': post.id,
      });
      _tagCounts.remove(tag);
    }
    try {
      await batch.commit();
    } catch (_) {
      // A suggestion-index failure must not turn an already-saved post into
      // a failed save. Typed hashtags remain usable; deployment can backfill.
    }
  }

  void _circleQuery(String key, Query<Data> query) =>
      _watch(key, query, (docs) {
        _buckets[key] = {for (final d in docs) d.id: d.data()};
        _mergeCircles();
      });
  DateTime _date(dynamic value) =>
      value is Timestamp ? value.toDate() : DateTime.now();

  Future<void> _ensurePrayerFollow(String id) async {
    if (_closed ||
        homeActivity.follows.containsKey(id) ||
        !_following.add(id)) {
      return;
    }
    try {
      final loaded = posts.where((post) => post.id == id).firstOrNull;
      if (loaded != null) {
        if (loaded.kind != PostKind.prayer ||
            loaded.authorId == currentUserId) {
          return;
        }
      } else {
        final source = await db.doc('posts/$id').get();
        if (!source.exists ||
            source.data()?['kind'] != 'prayer' ||
            source.data()?['authorId'] == currentUserId) {
          return;
        }
      }
      if (_closed) return;
      final ref = db.doc('users/$currentUserId/prayerFollows/$id');
      await db.runTransaction((transaction) async {
        final existing = await transaction.get(ref);
        if (!existing.exists) {
          transaction.set(ref, {
            'since': FieldValue.serverTimestamp(),
            'ignored': false,
          });
        }
      });
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') _failed(error);
    } finally {
      _following.remove(id);
    }
  }

  bool _canReadPost(Data data) =>
      !_membershipLoaded ||
      data['authorId'] == currentUserId ||
      data['isPublic'] == true ||
      List<String>.from(data['circleIds']).any(_joinedCircleIds.contains);

  void _syncFollowedPosts() {
    final ids = homeActivity.follows.entries
        .where((entry) {
          final known = _buckets['followed/${entry.key}-posts']?[entry.key];
          return !entry.value.ignored && (known == null || _canReadPost(known));
        })
        .map((entry) => entry.key)
        .toSet();
    for (final key
        in _subscriptions.keys
            .where(
              (key) =>
                  key.startsWith('followed/') &&
                  !ids.contains(key.substring(9, key.length - 6)),
            )
            .toList()) {
      _subscriptions.remove(key)?.cancel();
      final id = key.substring(9, key.length - 6);
      final follow = homeActivity.follows[id];
      // Retain only the destination record so rejoining can resume the follow.
      if (follow == null || follow.ignored) _buckets.remove(key);
    }
    for (final id in ids) {
      final key = 'followed/$id-posts';
      if (_subscriptions.containsKey(key)) continue;
      _subscriptions[key] = db
          .doc('posts/$id')
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snapshot) {
              if (_closed ||
                  !_subscriptions.containsKey(key) ||
                  snapshot.metadata.hasPendingWrites ||
                  snapshot.metadata.isFromCache) {
                return;
              }
              _buckets[key] = snapshot.exists ? {id: snapshot.data()!} : {};
              _syncFollowedPosts();
              _changed();
            },
            onError: (Object error) {
              if (_closed) return;
              if (error is FirebaseException &&
                  error.code == 'permission-denied') {
                _subscriptions.remove(key)?.cancel();
                _buckets.remove(key);
                _mergePosts();
                _changed();
              } else {
                _failed(error);
              }
            },
          );
    }
    _mergePosts();
  }

  Future<void> _refreshCommentCount(Post post) async {
    if (_closed ||
        post.deleting ||
        post.moderated ||
        !posts.contains(post) ||
        !_countingComments.add(post.id)) {
      return;
    }
    try {
      final count = await db
          .collection('posts/${post.id}/comments')
          .count()
          .get();
      if (!_closed && posts.contains(post)) {
        post.commentCount = count.count;
        _changed();
      }
    } catch (error) {
      // Web aggregation may return a raw FirebaseError after a post becomes
      // private. Catch that expected revocation as well as the Dart wrapper.
      final denied = error is FirebaseException
          ? error.code == 'permission-denied'
          : error.toString().contains('[code=permission-denied]');
      if (!denied) _failed(error);
    } finally {
      _countingComments.remove(post.id);
    }
  }

  @override
  void refreshCommentCounts() {
    for (final post in visiblePosts) {
      _refreshCommentCount(post);
    }
  }

  @override
  void saveDarkMode(bool value) {
    final old = darkMode;
    super.saveDarkMode(value);
    _save(
      () => db.doc('users/$currentUserId/preferences/appearance').set({
        'darkMode': value,
      }),
      rollback: () {
        if (darkMode == value) {
          darkMode = old;
          _changed();
        }
      },
    );
  }

  @override
  void saveNotificationRule(String key, NotificationRule? rule) {
    final old = notifications.rules[key];
    super.saveNotificationRule(key, rule);
    _save(
      () {
        final ref = db.doc('users/$currentUserId/notifications/$key');
        return rule == null ? ref.delete() : ref.set(rule.toData());
      },
      rollback: () {
        if (identical(notifications.rules[key], rule))
          super.saveNotificationRule(key, old);
      },
    );
  }

  @override
  void markActivityRead(String key, DateTime at) {
    final old = homeActivity.reads[key];
    if (old != null && !at.isAfter(old)) return;
    homeActivity.reads[key] = at;
    _changed();
    _save(
      () => db.runTransaction((transaction) async {
        final ref = db.doc('users/$currentUserId/activityReads/$key');
        final existing = await transaction.get(ref);
        if (existing.data()?['at'] is Timestamp &&
            !_date(existing.data()!['at']).isBefore(at))
          return;
        transaction.set(ref, {'at': Timestamp.fromDate(at)});
      }),
      rollback: () {
        if (homeActivity.reads[key] == at) {
          if (old == null) {
            homeActivity.reads.remove(key);
          } else {
            homeActivity.reads[key] = old;
          }
        }
      },
    );
  }

  @override
  void markRequestsRead() {
    final versions = <String, String>{
      for (final id in incomingFriends.where((id) => !safety.hides(id)))
        'friend-$id': friendRequestVersions[id] ?? 'legacy',
      for (final invite in invites.where(
        (invite) => !safety.hides(invite.fromId),
      ))
        'invite-${invite.circleId}': invite.version,
    };
    for (final entry in versions.entries.where(
      (entry) => homeActivity.requestVersions[entry.key] != entry.value,
    )) {
      final old = homeActivity.requestVersions[entry.key];
      homeActivity.requestVersions[entry.key] = entry.value;
      _save(
        () => db.doc('users/$currentUserId/activityReads/${entry.key}').set({
          'version': entry.value,
        }),
        rollback: () {
          if (old == null) {
            homeActivity.requestVersions.remove(entry.key);
          } else {
            homeActivity.requestVersions[entry.key] = old;
          }
        },
      );
    }
  }

  @override
  void ignorePrayerUpdates(String postId, bool ignored) => _save(
    () => db.doc('users/$currentUserId/prayerFollows/$postId').update({
      'ignored': ignored,
    }),
  );
  // Update canonical objects in place so already-open detail screens stay current.
  void _mergePosts() {
    now = DateTime.now();
    final records = <String, Data>{};
    for (final entry in _buckets.entries.where(
      (e) => e.key.endsWith('-posts') || e.key.startsWith('circle-posts/'),
    )) {
      records.addAll(entry.value);
    }
    if (_membershipLoaded) {
      // A followed prayer can remain in a bucket while permission events arrive.
      // Retire its children and open pages as soon as Circle access is revoked.
      records.removeWhere((_, data) => !_canReadPost(data));
    }
    posts.removeWhere(
      (p) =>
          !p.draft &&
          !records.containsKey(p.id) &&
          !_publishingPosts.contains(p.id),
    );
    final byId = {for (final post in posts.reversed) post.id: post};
    for (final entry in records.entries) {
      final d = entry.value;
      final existing = byId[entry.key];
      final p =
          existing ??
          Post(
            id: entry.key,
            authorId: d['authorId'],
            kind: d['kind'] == 'goal' ? PostKind.goal : PostKind.prayer,
            title: d['title'],
            description: d['description'],
            createdAt: _date(d['createdAt']),
            days: d['days'],
            frequency: GoalFrequency.fromStorage(d['frequency']),
            prayerDuration: d['prayerDuration'] as int?,
            prayerDurationUnit: PrayerDurationUnit.fromStorage(
              d['prayerDurationUnit'],
            ),
            tags: List<String>.from((d['tags'] as Map).keys),
          );
      if (existing == null) posts.add(p);
      _publishingPosts.remove(p.id);
      p.createdAt = _date(d['createdAt']);
      p.prayerDuration = d['prayerDuration'] as int?;
      p.prayerDurationUnit = PrayerDurationUnit.fromStorage(
        d['prayerDurationUnit'],
      );
      p.draft = false;
      p.isPublic = d['isPublic'];
      p.answered = d['answered'];
      p.answeredChangedAt = d['answeredChangedAt'] is Timestamp
          ? _date(d['answeredChangedAt'])
          : null;
      p.prayerActivityAt = d['updatedAt'] is Timestamp
          ? _date(d['updatedAt'])
          : p.prayerActivityAt;
      p.deleting = d['deleting'] == true;
      p.moderated = d['moderated'] == true;
      p.circleIds
        ..clear()
        ..addAll(List<String>.from(d['circleIds']));
      if (p.deleting || p.moderated || p.prayerEnded(now)) {
        if (p.moderated) {
          p.updates.clear();
          p.likes.clear();
        }
        for (final prefix in _postWatches) {
          _histories.remove('$prefix/${p.id}')?.dispose();
          _subscriptions.remove('$prefix/${p.id}')?.cancel();
        }
      } else if (!_subscriptions.containsKey('comment-head/${p.id}')) {
        _watch(
          'comment-head/${p.id}',
          db
              .collection('posts/${p.id}/comments')
              .orderBy('createdAt', descending: true)
              .limit(1),
          (docs) {
            p.latestOtherCommentAt =
                docs.isNotEmpty &&
                    docs.first.data()['authorId'] != currentUserId &&
                    !safety.hides(docs.first.data()['authorId'] as String) &&
                    docs.first.data()['moderated'] != true
                ? _date(docs.first.data()['createdAt'])
                : null;
            p.latestOtherCommentAuthorId = p.latestOtherCommentAt == null
                ? null
                : docs.first.data()['authorId'] as String;
            _refreshCommentCount(p);
          },
        );
        if (p.kind == PostKind.prayer) {
          _watch('likes/${p.id}', db.collection('posts/${p.id}/likes'), (docs) {
            p.likes
              ..clear()
              ..addAll(docs.map((d) => d.id));
            final recent =
                docs
                    .where(
                      (d) =>
                          d.id != currentUserId &&
                          !safety.hides(d.id) &&
                          d.data()['createdAt'] is Timestamp,
                    )
                    .toList()
                  ..sort(
                    (a, b) =>
                        _date(b.data()['createdAt'])
                            .compareTo(_date(a.data()['createdAt'])),
                  );
            p.latestOtherLikeAt = recent.isEmpty
                ? null
                : _date(recent.first.data()['createdAt']);
            p.latestOtherLikeAuthorId = recent.isEmpty ? null : recent.first.id;
          });
          _watch(
            'updates/${p.id}',
            db.collection('posts/${p.id}/updates').orderBy('createdAt'),
            (docs) {
              p.updates
                ..clear()
                ..addAll(
                  docs.map(
                    (s) => PrayerUpdate(
                      s.data()['text'],
                      _date(s.data()['createdAt']),
                      id: s.id,
                      moderated: s.data()['moderated'] == true,
                    ),
                  ),
                );
              final visible = visibleUpdates(p);
              if (visible.isNotEmpty &&
                  (p.prayerActivityAt == null ||
                      visible.last.createdAt.isAfter(p.prayerActivityAt!))) {
                p.prayerActivityAt = visible.last.createdAt;
              }
            },
          );
        } else {
          _watch('checkIns/${p.id}', db.collection('posts/${p.id}/checkIns'), (
            docs,
          ) {
            p.checkIns
              ..clear()
              ..addAll({
                for (final s in docs)
                  s.data()['day'] as int: s.data()['done'] as bool,
              });
            p.settleMisses(DateTime.now());
          });
        }
      }
    }
    for (final entry in _commentPages.entries) {
      if (!records.containsKey(entry.value) ||
          records[entry.value]?['deleting'] == true ||
          records[entry.value]?['moderated'] == true) {
        entry.key.close('Comments are no longer available.');
      }
    }
    for (final prefix in ['likes', 'updates', 'checkIns', 'comment-head']) {
      _cancelWatches(
        (key) =>
            key.startsWith('$prefix/') &&
            !records.containsKey(key.substring(prefix.length + 1)),
      );
    }
    _cleanupExpiredPrayers();
  }

  // Spark cleanup runs on login and once a minute while the owner is online.
  // Existing batched deletion removes children and both halves of every like.
  void _cleanupExpiredPrayers() {
    if (_closed || _deletionPending) return;
    for (final post in posts.toList()) {
      if (post.authorId != currentUserId ||
          post.draft ||
          !post.prayerEnded(now) ||
          !_expiringPrayers.add(post.id)) {
        continue;
      }
      _save(() async {
        try {
          await PostDeletion(
            db: db,
            authorId: currentUserId,
          ).run(db.doc('posts/${post.id}'), expiredPrayerOnly: true);
        } finally {
          _expiringPrayers.remove(post.id);
        }
      });
    }
  }

  void _mergeCircles() {
    final records = <String, Data>{};
    for (final e in _buckets.entries.where(
      (e) => e.key.endsWith('-circles') || e.key.startsWith('invited-circle/'),
    )) {
      records.addAll(e.value);
    }
    for (final group in circles.where(
      (group) =>
          !records.containsKey(group.id) && !_newCircles.contains(group.id),
    )) {
      group.members.remove(currentUserId);
      group.access.remove(currentUserId);
      group.messages.clear();
      group.messageHistory = null;
      group.messageContext.clear();
      group.replyTargets.clear();
      closeMessageContext(group);
      _syncReplyTargets(group);
      group.pinnedMessageId = null;
      group.pinnedMessage = null;
    }
    circles.removeWhere(
      (g) => !records.containsKey(g.id) && !_newCircles.contains(g.id),
    );
    final byId = {for (final group in circles.reversed) group.id: group};
    for (final e in records.entries) {
      final d = e.value;
      final existing = byId[e.key];
      final g =
          existing ??
          Circle(
            id: e.key,
            name: d['name'],
            adminId: d['adminId'],
            isPublic: d['isPublic'],
          );
      if (existing == null) circles.add(g);
      _newCircles.remove(g.id);
      g.allCanWrite = d['defaultFullAccess'];
      g.pinnedMessageId = d['pinnedMessageId'] as String?;
      g.pinVersion = d['pinVersion'] as String?;
      g.pinnedAt = d['pinnedAt'] == null ? null : _date(d['pinnedAt']);
      g.members
        ..clear()
        ..addAll(List<String>.from(d['memberIds']));
      if (_membershipLoaded && !_joinedCircleIds.contains(g.id)) {
        g.members.remove(currentUserId);
      }
      g.access
        ..clear()
        ..addAll(
          (d['access'] as Map).map(
            (k, v) => MapEntry(k as String, v == 'full'),
          ),
        );
      final key = 'chat/${g.id}';
      if (g.members.contains(currentUserId) &&
          !_subscriptions.containsKey(key)) {
        g.messageHistory = _watchHistory(
          key,
          db.collection('circles/${g.id}/messages'),
          (docs) {
            g.messages
              ..clear()
              ..addAll(docs.map((s) => _messageRecord(s.id, s.data())));
            _syncReplyTargets(g);
            _watchPin(g);
          },
        );
      }
      if (!g.members.contains(currentUserId)) {
        _histories.remove(key)?.dispose();
        _subscriptions.remove(key)?.cancel();
        g.messageHistory = null;
        g.messages.clear();
        g.messageContext.clear();
        g.replyTargets.clear();
        closeMessageContext(g);
      }
      _syncReplyTargets(g);
      _watchPin(g);
    }
    _cancelWatches(
      (key) =>
          key.startsWith('chat/') &&
          !circles.any(
            (group) =>
                group.id == key.substring(5) &&
                group.members.contains(currentUserId),
          ),
    );
    for (final id in _pinTargets.keys.toList()) {
      if (!circles.any(
        (g) => g.id == id && g.members.contains(currentUserId),
      )) {
        _pinTargets.remove(id);
        _subscriptions.remove('pin/$id')?.cancel();
      }
    }
  }

  Comment _messageRecord(String id, Data d) => Comment(
    d['authorId'],
    d['text'],
    _date(d['createdAt']),
    id: id,
    moderated: d['moderated'] == true,
    replyToId: d['replyToId'] as String?,
    mentions: MessageMention.fromData(d['mentions']),
  );

  // Watch unique references so old replies follow removal and moderation too.
  void _syncReplyTargets(Circle group) {
    final prefix = 'reply/${group.id}/';
    final loaded = {
      ...group.messages.map((m) => m.id),
      ...group.messageContext.map((m) => m.id),
    };
    final ids = group.members.contains(currentUserId)
        ? [...group.messages, ...group.messageContext]
              .map((m) => m.replyToId)
              .whereType<String>()
              .where((id) => !loaded.contains(id))
              .toSet()
        : <String>{};
    for (final key
        in _subscriptions.keys
            .where(
              (key) =>
                  key.startsWith(prefix) &&
                  !ids.contains(key.substring(prefix.length)),
            )
            .toList()) {
      _subscriptions.remove(key)?.cancel();
      group.replyTargets.remove(key.substring(prefix.length));
    }
    for (final id in ids) {
      final key = '$prefix$id';
      if (_subscriptions.containsKey(key)) continue;
      _subscriptions[key] = db
          .doc('circles/${group.id}/messages/$id')
          .snapshots()
          .listen(
            (snapshot) {
              if (_closed ||
                  !_subscriptions.containsKey(key) ||
                  !group.members.contains(currentUserId)) {
                return;
              }
              final data = snapshot.data();
              if (data == null) {
                group.replyTargets.remove(id);
                group.messages.removeWhere((m) => m.id == id);
                group.messageContext.removeWhere((m) => m.id == id);
              } else {
                group.replyTargets[id] = _messageRecord(id, data);
              }
              _changed();
            },
            onError: (Object error) {
              group.replyTargets.remove(id);
              group.messages.removeWhere((m) => m.id == id);
              group.messageContext.removeWhere((m) => m.id == id);
              _changed();
            },
          );
    }
  }

  @override
  void closeMessageContext(Circle group) {
    if (_closed) {
      group.messageContext.clear();
      return;
    }
    final id = group.id;
    _contextGenerations[id] = (_contextGenerations[id] ?? 0) + 1;
    final pending = _contextPending.remove(id);
    if (pending != null && !pending.isCompleted) pending.complete();
    _subscriptions.remove('message-context/$id')?.cancel();
    super.closeMessageContext(group);
    _syncReplyTargets(group);
  }

  @override
  Future<void> loadMessageContext(Circle group, Comment message) async {
    if (_closed || _deletionPending || !group.members.contains(currentUserId)) {
      throw StateError('This Circle is unavailable.');
    }
    closeMessageContext(group);
    final generation = _contextGenerations[group.id];
    final key = 'message-context/${group.id}';
    final ready = Completer<void>();
    _contextPending[group.id] = ready;
    final query = db
        .collection('circles/${group.id}/messages')
        .orderBy('createdAt')
        .orderBy(FieldPath.documentId)
        .startAt([Timestamp.fromDate(message.createdAt), message.id])
        .limit(LiveHistory.pageSize);
    _subscriptions[key] = query
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (_closed ||
                _deletionPending ||
                !_subscriptions.containsKey(key) ||
                _contextGenerations[group.id] != generation ||
                !group.members.contains(currentUserId) ||
                snapshot.metadata.hasPendingWrites) {
              return;
            }
            group.messageContext
              ..clear()
              ..addAll(
                snapshot.docs.map((d) => _messageRecord(d.id, d.data())),
              );
            _syncReplyTargets(group);
            _changed();
            // An empty cache is not proof that an older message has disappeared.
            if (!ready.isCompleted &&
                (!snapshot.metadata.isFromCache ||
                    snapshot.docs.any((doc) => doc.id == message.id))) {
              ready.complete();
            }
          },
          onError: (Object error) {
            if (_closed || _contextGenerations[group.id] != generation) return;
            if (!ready.isCompleted) ready.completeError(error);
            closeMessageContext(group);
            _failed(error);
          },
        );
    try {
      await ready.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      if (_contextGenerations[group.id] == generation) {
        closeMessageContext(group);
      }
      rethrow;
    } finally {
      if (_contextPending[group.id] == ready) _contextPending.remove(group.id);
    }
  }

  // A pin can outlive the bounded, recent-message query.
  void _watchPin(Circle group) {
    final id = group.members.contains(currentUserId)
        ? group.pinnedMessageId
        : null;
    final loaded = id == null
        ? null
        : group.messages.where((message) => message.id == id).firstOrNull;
    if (loaded != null) {
      _subscriptions.remove('pin/${group.id}')?.cancel();
      _pinTargets.remove(group.id);
      group.pinnedMessage = loaded;
      group.pinLoaded = true;
      return;
    }
    if (id != null && _pinTargets[group.id] == id) return;
    _subscriptions.remove('pin/${group.id}')?.cancel();
    _pinTargets.remove(group.id);
    group.pinnedMessage = null;
    group.pinLoaded = false;
    if (id == null) return;
    _pinTargets[group.id] = id;
    _subscriptions['pin/${group.id}'] = db
        .doc('circles/${group.id}/messages/$id')
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (_closed ||
                _pinTargets[group.id] != id ||
                !group.members.contains(currentUserId) ||
                snapshot.metadata.hasPendingWrites) {
              return;
            }
            final d = snapshot.data();
            group.pinLoaded = true;
            group.pinnedMessage = d == null ? null : _messageRecord(id, d);
            _changed();
          },
          onError: (Object error) {
            if (_pinTargets[group.id] != id) return;
            group.pinnedMessage = null;
            group.pinLoaded = true;
            _changed();
          },
        );
  }

  // Drafts remain local until sharing is confirmed, so Back creates no orphan.
  @override
  void share(
    Post post, {
    required bool publicly,
    required Set<String> circleIds,
  }) {
    final ids = List<String>.from(circleIds);
    if (ids.length > 5) {
      _writeFailed = true;
      _error = 'For this beta, choose up to five circles per item.';
      _changed();
      return;
    }
    if (post.draft) _publishingPosts.add(post.id);
    _save(() async {
      safety.requirePosting();
      requireSafeText([post.title, post.description, ...post.tags]);
      final ref = db.doc('posts/${post.id}');
      if (post.draft) {
        await ref.set({
          'authorId': currentUserId,
          'kind': post.kind.name,
          'title': post.title,
          'description': post.description,
          'createdAt': FieldValue.serverTimestamp(),
          'days': post.days,
          if (post.frequency != GoalFrequency.daily)
            'frequency': post.frequency.name,
          if (post.prayerDuration != null) ...{
            'prayerDuration': post.prayerDuration,
            'prayerDurationUnit': post.prayerDurationUnit.name,
          },
          'tags': {for (final tag in post.tags) tag: true},
          'isPublic': publicly,
          'answered': false,
          'circleIds': ids,
        });
        post.draft = false;
      } else {
        await ref.update({'isPublic': publicly, 'circleIds': ids});
      }
      if (publicly) await _publishHashtags(post);
    });
  }

  @override
  void deletePost(Post post) {
    if (post.authorId != currentUserId) return;
    if (post.draft) {
      super.deletePost(post);
      return;
    }
    _save(() async {
      // Child reads lose permission when the parent disappears. Cancel first,
      // so their late errors cannot make another action appear to fail.
      for (final prefix in _postWatches) {
        await _subscriptions.remove('$prefix/${post.id}')?.cancel();
      }
      try {
        await PostDeletion(
          db: db,
          authorId: currentUserId,
        ).run(db.doc('posts/${post.id}'));
      } catch (_) {
        // Keep a rejected deletion available. A frozen post remains locked for
        // retry; a post that was not frozen can restore its normal listeners.
        _mergePosts();
        rethrow;
      }
    });
  }

  @override
  void removeFromCircle(Post post, Circle group) => _save(
    () => db.doc('posts/${post.id}').update({
      'circleIds': FieldValue.arrayRemove([group.id]),
    }),
  );
  @override
  void addComment(Post post, String text, {Circle? circle}) {
    if (text.trim().isEmpty) return;
    _save(() async {
      safety.requirePosting();
      requireSafeText([text]);
      if (safety.hides(post.authorId)) {
        throw StateError('Direct interactions are blocked.');
      }
      final comment = db.collection('posts/${post.id}/comments').doc();
      final batch = db.batch();
      batch.set(comment, {
        'authorId': currentUserId,
        'text': text.trim(),
        'circleId': circle?.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (circle == null && _tracksFeedFeedback(post)) {
        // Replacing the marker caps a conversation at one comment contribution.
        batch.set(
          _feedbackRef(post.id),
          FeedFeedback(tags: post.tags, commentId: comment.id).toData(),
        );
      }
      await batch.commit();
      if (post.kind == PostKind.prayer && post.authorId != currentUserId) {
        await _ensurePrayerFollow(post.id);
      }
      await _refreshCommentCount(post);
    });
  }

  @override
  OwnCommentPage openOwnComments() => OwnCommentPage(
    db.collectionGroup('comments').where('authorId', isEqualTo: currentUserId),
  );

  @override
  void deleteComment(String postId, Comment comment) => _save(() async {
    if (comment.authorId != currentUserId || comment.id.isEmpty) {
      throw StateError('You can only delete your own comments.');
    }
    await db.runTransaction((transaction) async {
      if (_feedFeedbackAvailable) {
        final feedback = await transaction.get(_feedbackRef(postId));
        if (feedback.data()?['commentId'] == comment.id) {
          transaction.delete(feedback.reference);
        }
      }
      transaction.delete(db.doc('posts/$postId/comments/${comment.id}'));
    });
    // History pages are static snapshots; remove the saved deletion there too.
    for (final entry in _commentPages.entries) {
      if (entry.value == postId) entry.key.removeComment(comment.id);
    }
    final post = posts.where((post) => post.id == postId).firstOrNull;
    if (post != null) await _refreshCommentCount(post);
  });

  @override
  void updatePrayer(
    Post post,
    String text,
    bool answered, {
    bool makePermanent = false,
  }) => _save(() async {
    safety.requirePosting();
    requireSafeText([text]);
    final batch = db.batch();
    batch.update(db.doc('posts/${post.id}'), {
      'answered': answered,
      if (answered != post.answered)
        'answeredChangedAt': FieldValue.serverTimestamp(),
      if (text.trim().isNotEmpty || answered != post.answered)
        'updatedAt': FieldValue.serverTimestamp(),
      if (makePermanent) ...{
        'prayerDuration': FieldValue.delete(),
        'prayerDurationUnit': FieldValue.delete(),
      },
    });
    if (text.trim().isNotEmpty) {
      batch.set(db.collection('posts/${post.id}/updates').doc(), {
        'text': text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  });
  @override
  void checkIn(Post post, bool done) {
    now = DateTime.now();
    final day = post.pendingDay(now);
    if (day == null) return;
    _save(() {
      safety.requirePosting();
      return db.doc('posts/${post.id}/checkIns/$day').set({
        'day': day,
        'done': done,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  void toggleLike(Post post) {
    if (post.kind != PostKind.prayer || !post.isPublic) return;
    _save(() async {
      safety.requirePosting();
      if (safety.hides(post.authorId)) {
        throw StateError('Direct interactions are blocked.');
      }
      final like = db.doc('posts/${post.id}/likes/$currentUserId');
      final interest = db.doc('users/$currentUserId/likes/${post.id}');
      await db.runTransaction((t) async {
        final existing = await t.get(like);
        final feedback = !existing.exists && _tracksFeedFeedback(post)
            ? await t.get(_feedbackRef(post.id))
            : null;
        if (existing.exists) {
          t.delete(like);
          t.delete(interest);
        } else {
          t.set(like, {
            'userId': currentUserId,
            'createdAt': FieldValue.serverTimestamp(),
          });
          t.set(interest, {'tags': post.tags});
          if (feedback?.data()?['skipped'] == true) {
            t.update(feedback!.reference, {'skipped': false});
          }
        }
      });
      if (post.authorId != currentUserId) await _ensurePrayerFollow(post.id);
    });
  }

  DocumentReference<Data> _feedbackRef(String postId) =>
      db.doc('users/$currentUserId/feedFeedback/$postId');

  bool _tracksFeedFeedback(Post post) =>
      _feedFeedbackAvailable &&
      post.isPublic &&
      post.authorId != currentUserId &&
      post.tags.isNotEmpty;

  @override
  void recordFeedSkip(Post post) {
    if (!_tracksFeedFeedback(post) ||
        !safety.canPost ||
        !visiblePost(post) ||
        post.deleting ||
        feedPreferences.engaged(post.id) ||
        post.likes.contains(currentUserId) ||
        feedPreferences.feedback[post.id]?.skipped == true ||
        !_pendingFeedSkips.add(post.id)) {
      return;
    }
    _save(() async {
      try {
        await db.runTransaction((transaction) async {
          final ref = _feedbackRef(post.id);
          final snapshot = await transaction.get(ref);
          final data = snapshot.data();
          if (data?['commentId'] != null || data?['skipped'] == true) return;
          // A concurrent like must take precedence over a skip.
          final like = await transaction.get(
            db.doc('posts/${post.id}/likes/$currentUserId'),
          );
          if (like.exists) return;
          transaction.set(
            ref,
            FeedFeedback(tags: post.tags, skipped: true).toData(),
          );
        });
      } finally {
        _pendingFeedSkips.remove(post.id);
      }
    });
  }

  @override
  Circle createCircle(String name, bool publicly, bool allCanWrite) {
    final g = super.createCircle(name, publicly, allCanWrite);
    _newCircles.add(g.id);
    _save(() async {
      final batch = db.batch();
      batch.set(db.doc('circles/${g.id}'), {
        'name': g.name,
        'adminId': currentUserId,
        'isPublic': publicly,
        'defaultFullAccess': allCanWrite,
        'memberIds': [currentUserId],
        'access': {currentUserId: 'full'},
      });
      batch.update(_membership, {
        'circleIds': FieldValue.arrayUnion([g.id]),
      });
      try {
        await batch.commit();
      } catch (_) {
        _newCircles.remove(g.id);
        circles.remove(g);
        rethrow;
      }
    });
    return g;
  }

  Future<void> _join(Circle group, {String? inviteId}) async {
    await _deduplicateMembership();
    await db.runTransaction((t) async {
      final ref = db.doc('circles/${group.id}');
      final d = (await t.get(ref)).data()!;
      final access = Map<String, dynamic>.from(d['access']);
      access.putIfAbsent(
        currentUserId,
        () => d['defaultFullAccess'] ? 'full' : 'restricted',
      );
      t.update(ref, {
        'memberIds': FieldValue.arrayUnion([currentUserId]),
        'access': access,
      });
      t.update(_membership, {
        'circleIds': FieldValue.arrayUnion([group.id]),
      });
      if (inviteId != null) t.delete(db.doc('circleInvites/$inviteId'));
    });
  }

  // Legacy duplicate indexes can be normalized by their owner without adding IDs.
  Future<void> _deduplicateMembership() => db.runTransaction((t) async {
    final snapshot = await t.get(_membership);
    final ids = List<String>.from(snapshot.data()?['circleIds'] ?? []);
    final unique = ids.toSet().toList();
    if (!snapshot.exists) {
      t.set(_membership, {'circleIds': <String>[]});
    } else if (unique.length != ids.length) {
      t.update(_membership, {'circleIds': unique});
    }
  });

  @override
  void join(Circle group) => _save(() => _join(group));
  @override
  void leaveCircle(Circle group) => _save(
    () => CircleMembership(
      db: db,
      actorId: currentUserId,
    ).remove(db.doc('circles/${group.id}'), currentUserId),
  );
  @override
  void kickMember(Circle group, String id) => _save(
    () => CircleMembership(
      db: db,
      actorId: currentUserId,
    ).remove(db.doc('circles/${group.id}'), id),
  );
  @override
  void setMemberAccess(Circle group, String id, bool full) {
    if (id == group.adminId) return;
    _save(
      () => db.doc('circles/${group.id}').update({
        'access.$id': full ? 'full' : 'restricted',
      }),
    );
  }

  @override
  void sendMessage(
    Circle group,
    String text, {
    String? replyToId,
    List<MessageMention> mentions = const [],
  }) {
    if (text.trim().isEmpty) return;
    _save(() {
      safety.requirePosting();
      requireSafeText([text]);
      final selected = MessageMention.trimmed(text, mentions);
      if (selected.length != mentions.length ||
          selected.length > maxMessageMentions ||
          selected.any(
            (m) => !group.members.contains(m.userId) || safety.hides(m.userId),
          )) {
        throw StateError(
          'A mentioned member is no longer available. Update the mention and try again.',
        );
      }
      if (replyToId != null && replyTarget(group, replyToId) == null) {
        throw StateError(
          'That message is no longer available. Cancel the reply and try again.',
        );
      }
      return db
          .collection('circles/${group.id}/messages')
          .add({
            'authorId': currentUserId,
            'text': text.trim(),
            'replyToId': ?replyToId,
            if (selected.isNotEmpty)
              'mentions': selected.map((m) => m.toData()).toList(),
            'createdAt': FieldValue.serverTimestamp(),
          })
          .then((_) {});
    });
  }

  @override
  CirclePinChange pinMessage(
    Circle group,
    String? messageId, {
    String? expectedVersion,
  }) {
    final change = CirclePinChange(nextId());
    _save(() async {
      if (messageId != null) safety.requirePosting();
      final ref = db.doc('circles/${group.id}');
      String? unavailable;
      await db.runTransaction((transaction) async {
        unavailable = null;
        final d = (await transaction.get(ref)).data();
        if (d == null ||
            d['adminId'] != currentUserId ||
            !(d['memberIds'] as List).contains(currentUserId) ||
            d['deleting'] == true) {
          unavailable = 'Only the circle admin can manage pinned messages.';
          return;
        }
        if (expectedVersion != null && d['pinVersion'] != expectedVersion) {
          unavailable = 'The pin has changed. Your undo was not applied.';
          return;
        }
        if (messageId != null) {
          final message = (await transaction.get(
            db.doc('circles/${group.id}/messages/$messageId'),
          )).data();
          if (message == null ||
              message['moderated'] == true ||
              safety.hides(message['authorId'])) {
            unavailable = 'That message is no longer available to pin.';
            return;
          }
        }
        change.previousMessageId = d['pinnedMessageId'] as String?;
        transaction.update(ref, {
          'pinnedMessageId': messageId,
          'pinnedAt': FieldValue.serverTimestamp(),
          'pinVersion': change.version,
        });
      });
      // Throw outside the SDK callback so Web preserves deliberate app messages.
      if (unavailable != null) throw StateError(unavailable!);
    });
    return change;
  }

  @override
  void invite(Circle group, String friendId) => _save(
    () => db.doc('circleInvites/${group.id}_$friendId').set({
      'circleId': group.id,
      'fromId': currentUserId,
      'toId': friendId,
      'createdAt': FieldValue.serverTimestamp(),
    }),
  );
  @override
  void answerInvite(Invite invitation, bool accept) => _save(() async {
    final id = '${invitation.circleId}_$currentUserId';
    if (accept) {
      await _join(circle(invitation.circleId), inviteId: id);
    } else {
      await db.doc('circleInvites/$id').delete();
    }
  });
  @override
  void requestFriend(String id) => _save(
    () => db.doc('friendships/${currentUserId}_$id').set({
      'fromId': currentUserId,
      'toId': id,
      'participantIds': [currentUserId, id],
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    }),
  );
  @override
  void answerFriend(String id, bool accept) => _save(() async {
    final ref = db.doc('friendships/${id}_$currentUserId');
    if (accept) {
      await ref.update({'status': 'accepted'});
    } else {
      await ref.delete();
    }
  });
  @override
  void unfriend(String id) => _save(() async {
    final a = db.doc('friendships/${currentUserId}_$id');
    final b = db.doc('friendships/${id}_$currentUserId');
    if ((await a.get()).exists) await a.delete();
    if ((await b.get()).exists) await b.delete();
  });
  @override
  void saveProfile(
    String name,
    String bio,
    String avatarCharacter,
    int avatarColor,
  ) => _save(() {
    safety.requirePosting();
    requireSafeText([name, bio]);
    return db.doc('profiles/$currentUserId').set({
      'name': name.trim(),
      'bio': bio.trim(),
      'avatar': profile.avatar,
      'avatarCharacter': avatarCharacter,
      'avatarColor': avatarColor,
    });
  });
  @override
  void dispose() {
    _closed = true;
    for (final history in _histories.values) {
      history.dispose();
    }
    _histories.clear();
    for (final pending in _feedPending.values) {
      if (!pending.isCompleted) pending.complete();
    }
    _feedPending.clear();
    for (final pending in _contextPending.values) {
      if (!pending.isCompleted) pending.complete();
    }
    _contextPending.clear();
    for (final page in _commentPages.keys) {
      page.close();
    }
    safety.removeListener(_safetyChanged);
    safety.dispose();
    _clock?.cancel();
    for (final sub in _subscriptions.values) {
      sub.cancel();
    }
    _subscriptions.clear();
    _buckets.clear();
    _blockedNames.clear();
    _joinedCircleIds.clear();
    for (final group in circles) {
      group.members.clear();
      group.access.clear();
      group.messages.clear();
      group.messageContext.clear();
      group.replyTargets.clear();
      group.pinnedMessage = null;
      group.pinnedMessageId = null;
    }
    for (final post in posts) {
      post.updates.clear();
      post.likes.clear();
      post.checkIns.clear();
      post.circleIds.clear();
    }
    circles.clear();
    posts.clear();
    people.clear();
    friends.clear();
    incomingFriends.clear();
    outgoingFriends.clear();
    invites.clear();
    sentCircleInvites.clear();
    feedPreferences.likes.clear();
    feedPreferences.feedback.clear();
    homeActivity.reads.clear();
    homeActivity.follows.clear();
    homeActivity.requestVersions.clear();
    notifications.rules.clear();
    super.dispose();
  }
}
