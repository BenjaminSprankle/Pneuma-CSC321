import 'message_mentions.dart';
export 'message_mentions.dart';

// Shared models and the Firebase-backed session interface.
import 'package:flutter/foundation.dart';

import 'community_safety.dart';
import 'comment_page.dart';
import 'own_comment_page.dart';
import 'feed_preferences.dart';
import 'feed_search.dart';
import 'home_activity.dart';
import 'pacific_calendar.dart';
import 'notification_preferences.dart';
import 'live_history.dart';

enum PostKind { goal, prayer }

enum PrayerDurationUnit {
  days('Day', 1),
  weeks('Week', 7),
  months('Month', 30);

  const PrayerDurationUnit(this.label, this.spanDays);
  final String label;
  final int spanDays;

  static PrayerDurationUnit fromStorage(Object? value) =>
      values.where((unit) => unit.name == value).firstOrNull ?? days;
}

enum GoalFrequency {
  daily('Daily', 1),
  everyOtherDay('Every other day', 2),
  weekly('Every week', 7),
  everyOtherWeek('Every other week', 14),
  monthly('Monthly', 30);

  const GoalFrequency(this.label, this.intervalDays);
  final String label;
  final int intervalDays;
  String get durationUnit => switch (this) {
    weekly || everyOtherWeek => 'weeks',
    monthly => 'months',
    _ => 'days',
  };
  int get durationUnitDays => switch (this) {
    weekly || everyOtherWeek => 7,
    monthly => 30,
    _ => 1,
  };

  static GoalFrequency fromStorage(Object? value) =>
      values.where((frequency) => frequency.name == value).firstOrNull ?? daily;
}

const profileCharacters = '123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const defaultAvatarColor = 0xff526b58;

String defaultProfileCharacter(String name) {
  final initial = name.trim().isEmpty ? '1' : name.trim()[0].toUpperCase();
  return profileCharacters.contains(initial) ? initial : '1';
}

// Small data classes describe records loaded from Firestore.
class Person {
  Person(
    this.id,
    this.name, {
    this.bio = '',
    this.avatar = 0,
    String? avatarCharacter,
    this.avatarColor = defaultAvatarColor,
  }) : avatarCharacter = avatarCharacter ?? defaultProfileCharacter(name);

  factory Person.fromProfile(String id, Map<String, dynamic> data) =>
      Person(id, 'Member')..updateProfile(data);

  void updateProfile(Map<String, dynamic> data) {
    name = data['name'] is String ? data['name'] : 'Member';
    bio = data['bio'] is String ? data['bio'] : '';
    // Preserve the old icon field for older app versions, without a migration.
    final icon = data['avatar'];
    avatar = icon is int && icon >= 0 && icon < 5 ? icon : 0;
    final character = data['avatarCharacter'];
    avatarCharacter =
        character is String &&
            character.length == 1 &&
            profileCharacters.contains(character)
        ? character
        : defaultProfileCharacter(name);
    final color = data['avatarColor'];
    avatarColor = color is int && color >= 0xff000000 && color <= 0xffffffff
        ? color
        : defaultAvatarColor;
  }

  final String id;
  String name;
  String bio;
  int avatar;
  String avatarCharacter;
  int avatarColor;
}

class Comment {
  Comment(
    this.authorId,
    this.text,
    this.createdAt, {
    this.id = '',
    this.moderated = false,
    this.replyToId,
    this.mentions = const [],
  });
  final String id;
  final bool moderated;
  final String authorId;
  final String text;
  final DateTime createdAt;
  final String? replyToId;
  final List<MessageMention> mentions;
  bool mentionsUser(String userId) => mentions.any(
    (mention) => mention.userId == userId && mention.validFor(text),
  );
}

class PrayerUpdate {
  PrayerUpdate(
    this.text,
    this.createdAt, {
    this.id = '',
    this.moderated = false,
  });
  final String id;
  final bool moderated;
  final String text;
  final DateTime createdAt;
}

class Post {
  Post({
    required this.id,
    required this.authorId,
    required this.kind,
    required this.title,
    required this.description,
    required this.createdAt,
    this.days = 100,
    this.frequency = GoalFrequency.daily,
    this.prayerDuration,
    this.prayerDurationUnit = PrayerDurationUnit.days,
    this.tags = const [],
    this.isPublic = false,
    this.answered = false,
    this.draft = false,
    this.deleting = false,
  });
  final String id;
  final String authorId;
  final PostKind kind;
  final String title;
  final String description;
  DateTime createdAt;
  final int days;
  final GoalFrequency frequency;
  // Null keeps existing prayers ongoing. Months use the same 30-day span as goals.
  int? prayerDuration;
  PrayerDurationUnit prayerDurationUnit;
  String get prayerDurationLabel => prayerDuration == null
      ? 'Always'
      : '$prayerDuration ${prayerDurationUnit.label.toLowerCase()}${prayerDuration == 1 ? '' : 's'}';
  DateTime? get prayerEndsAt =>
      kind == PostKind.prayer && prayerDuration != null
      ? createdAt.add(
          Duration(days: prayerDuration! * prayerDurationUnit.spanDays),
        )
      : null;
  bool prayerEnded(DateTime now) =>
      prayerEndsAt != null && !now.isBefore(prayerEndsAt!);
  String get durationLabel => days % frequency.durationUnitDays == 0
      ? '${days ~/ frequency.durationUnitDays} ${frequency.durationUnit}'
      : '$days days';
  final List<String> tags;
  bool isPublic;
  bool answered;
  bool draft;
  bool deleting;
  bool moderated = false;
  int? commentCount;
  DateTime? latestOtherCommentAt;
  String? latestOtherCommentAuthorId;
  DateTime? latestOtherLikeAt;
  String? latestOtherLikeAuthorId;
  DateTime? prayerActivityAt;
  DateTime? answeredChangedAt;
  final Set<String> circleIds = {};
  final Set<String> likes = {};
  final List<PrayerUpdate> updates = [];
  // Keys remain zero-based end days, preserving existing daily records.
  final Map<int, bool> checkIns = {};

  int elapsedDays(DateTime now) =>
      PacificCalendar.date(now)
          .difference(PacificCalendar.date(createdAt))
          .inDays
          .clamp(0, days);
  DateTime checkInOpensAt(int day) => PacificCalendar.midnight(
    PacificCalendar.date(createdAt).add(Duration(days: day + 1)),
  );
  DateTime checkInClosesAt(int day) => PacificCalendar.midnight(
    PacificCalendar.date(createdAt).add(Duration(days: day + 2)),
  );
  bool goalActive(DateTime now) => now.isBefore(checkInClosesAt(days - 1));
  int get plannedCheckIns => (days / frequency.intervalDays).ceil();
  int checkInDay(int index) =>
      ((index + 1) * frequency.intervalDays).clamp(1, days) - 1;
  int elapsedCheckIns(DateTime now) => elapsedDays(now) == days
      ? plannedCheckIns
      : elapsedDays(now) ~/ frequency.intervalDays;
  int get successfulCheckIns {
    var count = 0;
    for (var index = 0; index < plannedCheckIns; index++) {
      if (checkIns[checkInDay(index)] == true) count++;
    }
    return count;
  }

  double get completion => successfulCheckIns / plannedCheckIns * 100;
  double faithfulness(DateTime now) => elapsedCheckIns(now) == 0
      ? 0
      : successfulCheckIns / elapsedCheckIns(now) * 100;

  DateTime? nextCheckInAt(DateTime now) {
    final index = elapsedCheckIns(now);
    return index == plannedCheckIns ? null : checkInOpensAt(checkInDay(index));
  }

  // Answers are immutable and open only on the scheduled Pacific date.
  int? pendingDay(DateTime now) {
    final elapsed = elapsedCheckIns(now);
    if (elapsed == 0) return null;
    final day = checkInDay(elapsed - 1);
    if (now.isBefore(checkInClosesAt(day)) && !checkIns.containsKey(day)) {
      return day;
    }
    return null;
  }

  // Only scheduled check-ins can become misses, including after the goal ends.
  void settleMisses(DateTime now) {
    final elapsed = elapsedCheckIns(now);
    for (var i = 0; i < elapsed; i++) {
      final day = checkInDay(i);
      if (!now.isBefore(checkInClosesAt(day))) {
        checkIns.putIfAbsent(day, () => false);
      }
    }
  }

  // Use one section per check-in for short goals, up to ten grouped sections.
  // A section is green only when all its scheduled check-ins were successful.
  // For goals with fewer than ten check-ins, unused sections stay at the end.
  List<bool> get dots {
    final sections = plannedCheckIns.clamp(1, 10);
    return List.generate(10, (section) {
      if (section >= sections) return false;
      final start = (section * plannedCheckIns / sections).ceil();
      final end = ((section + 1) * plannedCheckIns / sections).ceil();
      return end > start &&
          List.generate(
            end - start,
            (i) => checkIns[checkInDay(start + i)] == true,
          ).every((done) => done);
    });
  }

  DateTime get activityAt =>
      prayerActivityAt ??
      (updates.isEmpty ? createdAt : updates.last.createdAt);
}

class Circle {
  Circle({
    required this.id,
    required this.name,
    required this.adminId,
    required this.isPublic,
    this.allCanWrite = true,
  });
  final String id;
  final String name;
  final String adminId;
  final bool isPublic;
  bool allCanWrite;
  final Set<String> members = {};
  final List<Comment> messages = [];
  LiveHistory? messageHistory;
  final List<Comment> messageContext = [];
  final Map<String, Comment> replyTargets = {};
  String? pinnedMessageId;
  String? pinVersion;
  DateTime? pinnedAt;
  Comment? pinnedMessage;
  bool pinLoaded = false;
  // Explicit overrides can restrict one member even when new members get full access.
  final Map<String, bool> access = {};
  bool canWrite(String personId) =>
      members.contains(personId) &&
      (personId == adminId || (access[personId] ?? allCanWrite));
}

// The transaction fills the previous pointer so Undo restores the actual prior
// pin. Its version prevents Undo from overwriting a newer change on another device.
class CirclePinChange {
  CirclePinChange(this.version);
  final String version;
  String? previousMessageId;
}

class Invite {
  Invite(this.circleId, this.fromId, {this.version = 'legacy'});
  final String circleId;
  final String fromId;
  final String version;
}

// One signed-in session owns canonical records, with sharing by reference.
// FirebaseStore implements persistence; there is no local demo implementation.
abstract class AppStore extends ChangeNotifier {
  AppStore({required this.currentUserId, required String name})
    : now = DateTime.now() {
    profile = Person(currentUserId, name);
    people[currentUserId] = profile;
  }
  final String currentUserId;
  DateTime now;
  final Map<String, Person> people = {};
  final List<Post> posts = [];
  final List<Circle> circles = [];
  final Set<String> friends = {};
  final Set<String> incomingFriends = {};
  final Set<String> outgoingFriends = {};
  final List<Invite> invites = [];
  final Map<String, Set<String>> sentCircleInvites = {};
  final FeedPreferences feedPreferences = FeedPreferences();
  final HomeActivity homeActivity = HomeActivity();
  final NotificationPreferences notifications = NotificationPreferences();
  bool? darkMode;
  void saveDarkMode(bool value) {
    darkMode = value;
    notifyListeners();
  }

  void saveNotificationRule(String key, NotificationRule? rule) {
    if (rule == null) {
      notifications.rules.remove(key);
    } else {
      notifications.rules[key] = rule;
    }
    notifyListeners();
  }

  final Map<String, String> friendRequestVersions = {};
  void markActivityRead(String key, DateTime at) {}
  void markRequestsRead() {}
  void ignorePrayerUpdates(String postId, bool ignored) {}
  void refreshCommentCounts() {}
  Map<String, int> get tagInterests => feedPreferences.tagScores;
  late final Person profile;

  // Save state and IDs are supplied by the live backend.
  CommunitySafety get safety;
  bool visiblePost(Post post) =>
      safety.ready &&
      !post.moderated &&
      !safety.hides(post.authorId) &&
      !post.prayerEnded(now);
  Iterable<Post> get visiblePosts =>
      posts.where((post) => !post.draft && !post.deleting && visiblePost(post));
  Iterable<Post> get publicPosts => visiblePosts.where((post) => post.isPublic);

  List<Comment> visibleComments(Iterable<Comment> comments) => comments
      .where((c) => safety.ready && !c.moderated && !safety.hides(c.authorId))
      .toList();
  Iterable<String> mentionableMembers(Circle group) =>
      group.members.where((id) => id != currentUserId && !safety.hides(id));

  List<Comment> visibleMessages(Circle group) =>
      visibleComments(group.messages);
  Comment? visiblePin(Circle group) {
    if (!safety.ready || !group.members.contains(currentUserId)) return null;
    final id = group.pinnedMessageId;
    if (id == null) return null;
    final message = group.pinLoaded || group.pinnedMessage?.id == id
        ? group.pinnedMessage
        : group.messages.where((message) => message.id == id).firstOrNull;
    return message == null ||
            message.moderated ||
            safety.hides(message.authorId)
        ? null
        : message;
  }

  List<PrayerUpdate> visibleUpdates(Post post) =>
      post.updates.where((u) => safety.ready && !u.moderated).toList();
  bool get loading;
  bool get loadingMoreFeed => false;
  bool get hasMoreFeed => false;
  String? get feedLoadError => null;
  Future<void> loadMoreFeed() async {}
  Future<void> configureFeed({required bool friendsOnly, String? tag}) async {}
  String? feedTagRequest;
  void requestFeedTag(String tag) {
    feedTagRequest = normalizeHashtag(tag);
    notifyListeners();
  }

  Future<List<HashtagSuggestion>> suggestHashtags(String prefix) async {
    final counts = <String, int>{};
    for (final post in publicPosts) {
      for (final tag in post.tags.toSet()) {
        if (tag.startsWith(prefix)) {
          counts.update(tag, (count) => count + 1, ifAbsent: () => 1);
        }
      }
    }
    if (catalogueHashtag(prefix)) counts.putIfAbsent(prefix, () => 0);
    final tags = counts.keys.toList()
      ..sort((a, b) {
        final count = counts[b]!.compareTo(counts[a]!);
        return count == 0 ? a.compareTo(b) : count;
      });
    return tags
        .take(6)
        .map((tag) => HashtagSuggestion(tag, counts[tag]))
        .toList();
  }

  bool get saving;
  String? get error;
  bool get canDeleteAccount;
  bool get deletionPending;
  bool get deletingAccount;
  String? get deletionProgress;
  Future<void> deleteAccount(String password);
  Future<bool> flush();
  String nextId();
  CommentPage openComments(Post post);
  OwnCommentPage openOwnComments();
  Person person(String id) => people[id] ?? Person(id, 'Loading profile…');
  String blockedMemberName(String id) => people[id]?.name ?? 'Blocked member';
  Circle circle(String id) => circles.firstWhere((item) => item.id == id);

  // Own home never includes unfinished sharing drafts.
  List<Post> ownPosts(PostKind kind) => visiblePosts
      .where((post) => post.authorId == currentUserId && post.kind == kind)
      .toList();
  List<Post> circlePosts(Circle group, PostKind kind) =>
      !group.members.contains(currentUserId)
      ? []
      : visiblePosts
            .where(
              (post) => post.kind == kind && post.circleIds.contains(group.id),
            )
            .toList();
  List<Post> feedPosts(
    int tab, {
    bool friendsOnly = false,
    String search = '',
  }) {
    final filter = FeedSearch(search);
    final result = publicPosts
        .where(
          (post) =>
              (!friendsOnly || friends.contains(post.authorId)) &&
              filter.matches(
                postTags: post.tags,
                text:
                    '${post.title} ${post.description} ${people[post.authorId]?.name ?? ''}',
              ) &&
              (tab == 1
                  ? post.kind == PostKind.goal
                  : post.kind == PostKind.prayer &&
                        post.answered == (tab == 0)),
        )
        .toList();
    // Rank loaded posts using this account's saved tag preferences.
    final interests = tagInterests;
    int score(Post post) =>
        post.tags.toSet().fold(0, (sum, tag) => sum + (interests[tag] ?? 0));
    result.sort((a, b) {
      final preference = score(b).compareTo(score(a));
      if (preference != 0) return preference;
      final recent = b.activityAt.compareTo(a.activityAt);
      return recent == 0 ? a.id.compareTo(b.id) : recent;
    });
    return result;
  }

  Post create({
    required PostKind kind,
    required String title,
    required String description,
    int days = 100,
    GoalFrequency frequency = GoalFrequency.daily,
    int? prayerDuration,
    PrayerDurationUnit prayerDurationUnit = PrayerDurationUnit.days,
    String tags = '',
  }) {
    if (title.trim().isEmpty ||
        title.runes.length > 50 ||
        (kind == PostKind.goal && (days <= 1 || days > 36500))) {
      throw ArgumentError(
        'Enter a title and a goal duration greater than one day.',
      );
    }
    if (prayerDuration != null &&
        (kind != PostKind.prayer ||
            prayerDuration < 1 ||
            prayerDuration > 12)) {
      throw ArgumentError('Choose 1–12 days, weeks, or months for a prayer.');
    }
    safety.requirePosting();
    requireSafeText([title, description, tags]);
    final post = Post(
      id: nextId(),
      authorId: currentUserId,
      kind: kind,
      title: title.trim(),
      description: description.trim(),
      days: days,
      frequency: kind == PostKind.goal ? frequency : GoalFrequency.daily,
      prayerDuration: prayerDuration,
      prayerDurationUnit: prayerDurationUnit,
      createdAt: now,
      draft: true,
      tags: parseHashtags(tags),
    );
    posts.add(post);
    notifyListeners();
    return post;
  }

  void deletePost(Post post) {
    if (post.authorId != currentUserId) return;
    posts.remove(post);
    notifyListeners();
  }

  Circle createCircle(String name, bool publicly, bool allCanWrite) {
    safety.requirePosting();
    requireSafeText([name]);
    final group = Circle(
      id: nextId(),
      name: name.trim(),
      adminId: currentUserId,
      isPublic: publicly,
      allCanWrite: allCanWrite,
    )..members.add(currentUserId);
    circles.add(group);
    notifyListeners();
    return group;
  }

  // Persisted mutations are implemented by FirebaseStore.
  void share(
    Post post, {
    required bool publicly,
    required Set<String> circleIds,
  });
  void removeFromCircle(Post post, Circle group);
  void addComment(Post post, String text, {Circle? circle});
  void deleteComment(String postId, Comment comment);
  void updatePrayer(
    Post post,
    String text,
    bool answered, {
    bool makePermanent = false,
  });
  void checkIn(Post post, bool done);
  void toggleLike(Post post);
  void recordFeedSkip(Post post);
  void join(Circle group);
  void leaveCircle(Circle group);
  void kickMember(Circle group, String id);
  void setMemberAccess(Circle group, String id, bool full);
  void sendMessage(
    Circle group,
    String text, {
    String? replyToId,
    List<MessageMention> mentions = const [],
  });
  Future<void> loadMessageContext(Circle group, Comment message) async {}
  Future<void> loadOlderMessages(Circle group) async {
    await group.messageHistory?.loadMore();
  }

  void closeMessageContext(Circle group) {
    group.messageContext.clear();
  }

  Comment? replyTarget(Circle group, String? id) {
    if (id == null || !safety.ready || !group.members.contains(currentUserId)) {
      return null;
    }
    final target = group.replyTargets.values
        .followedBy(group.messages)
        .followedBy(group.messageContext)
        .where((message) => message.id == id)
        .firstOrNull;
    return target == null || target.moderated || safety.hides(target.authorId)
        ? null
        : target;
  }

  CirclePinChange pinMessage(
    Circle group,
    String? messageId, {
    String? expectedVersion,
  }) => throw UnsupportedError('Pinning is unavailable in this store.');
  void invite(Circle group, String friendId);
  void answerInvite(Invite invitation, bool accept);
  void requestFriend(String id);
  void answerFriend(String id, bool accept);
  void unfriend(String id);
  void saveProfile(
    String name,
    String bio,
    String avatarCharacter,
    int avatarColor,
  );
}

// Shared compact counts, with rounding at the boundary (999,999 -> 1m).
String compactCount(int count) {
  if (count < 1000) return '$count';
  final millions = count >= 999950;
  final value = count / (millions ? 1000000 : 1000);
  return '${value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}${millions ? 'm' : 'k'}';
}
