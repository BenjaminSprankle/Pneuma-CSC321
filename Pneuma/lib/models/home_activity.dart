import 'app_store.dart';
import 'notification_preferences.dart';

enum HomeActivityKind {
  prayer,
  update,
  progress,
  goalComment;

  String get label => switch (this) {
    prayer => 'Prayers',
    update => 'Updates',
    progress => 'Progress',
    goalComment => 'Goal comments',
  };
}

enum HomeListSort { newest, comments, priority }

class HomeActivityItem {
  const HomeActivityItem(this.post, this.kind, this.at);
  final Post post;
  final HomeActivityKind kind;
  final DateTime at;
  String get key => '${kind.name}-${post.id}';
}

class PrayerFollow {
  const PrayerFollow({required this.since, this.ignored = false});
  final DateTime since;
  final bool ignored;
}

// Private read timestamps acknowledge the activity that was actually displayed.
// Later activity remains unread, including when another device opens an old row.
class HomeActivity {
  final reads = <String, DateTime>{};
  final follows = <String, PrayerFollow>{};
  final requestVersions = <String, String>{};
  bool ready = false;
  bool unread(String key, DateTime at) =>
      at.isAfter(reads[key] ?? DateTime(1970));

  List<HomeActivityItem> inbox(AppStore store, {bool forBadge = false}) {
    final prefs = store.notifications;
    if (!ready ||
        !prefs.allows(
          forBadge ? NotificationOption.badges : NotificationOption.inbox,
        )) {
      return [];
    }
    final result = <HomeActivityItem>[];
    for (final post in store.visiblePosts) {
      final own = post.authorId == store.currentUserId;
      if (own &&
          post.kind == PostKind.goal &&
          prefs.allows(NotificationOption.goalCheckIns)) {
        final day = post.pendingDay(store.now);
        if (day != null) {
          final at = post.checkInOpensAt(day);
          if (unread('progress-${post.id}', at)) {
            result.add(HomeActivityItem(post, HomeActivityKind.progress, at));
          }
        }
      }
      final commentOption = post.kind == PostKind.prayer
          ? NotificationOption.prayerComments
          : NotificationOption.goalComments;
      final commentAt =
          own &&
              (post.latestOtherCommentAuthorId == null ||
                  !store.safety.hides(post.latestOtherCommentAuthorId!)) &&
              prefs.allows(
                commentOption,
                personId: post.latestOtherCommentAuthorId,
              )
          ? post.latestOtherCommentAt
          : null;
      final likeAt =
          own &&
              (post.latestOtherLikeAuthorId == null ||
                  !store.safety.hides(post.latestOtherLikeAuthorId!)) &&
              post.kind == PostKind.prayer &&
              prefs.allows(
                NotificationOption.prayerLikes,
                personId: post.latestOtherLikeAuthorId,
              )
          ? post.latestOtherLikeAt
          : null;
      final dates = [?commentAt, ?likeAt]..sort();
      if (dates.isNotEmpty) {
        final kind = post.kind == PostKind.prayer
            ? HomeActivityKind.prayer
            : HomeActivityKind.goalComment;
        if (unread('${kind.name}-${post.id}', dates.last)) {
          result.add(HomeActivityItem(post, kind, dates.last));
        }
      }
      final follow = follows[post.id];
      if (!own &&
          post.kind == PostKind.prayer &&
          follow != null &&
          !follow.ignored) {
        final updates = store.visibleUpdates(post);
        final updateAt = updates.isNotEmpty
            ? updates.last.createdAt
            : post.answeredChangedAt == null
            ? post.prayerActivityAt
            : null;
        final activity = [
          if (updateAt != null &&
              prefs.allows(
                NotificationOption.prayerUpdates,
                personId: post.authorId,
              ))
            updateAt,
          if (post.answeredChangedAt != null &&
              prefs.allows(
                NotificationOption.answeredPrayers,
                personId: post.authorId,
              ))
            post.answeredChangedAt!,
        ]..sort();
        if (activity.isNotEmpty &&
            activity.last.isAfter(follow.since) &&
            unread('update-${post.id}', activity.last)) {
          result.add(
            HomeActivityItem(post, HomeActivityKind.update, activity.last),
          );
        }
      }
    }
    result.sort((a, b) {
      final date = b.post.createdAt.compareTo(a.post.createdAt);
      return date == 0 ? a.key.compareTo(b.key) : date;
    });
    return result;
  }

  List<Post> library(AppStore store, PostKind kind, HomeListSort sort) {
    final result = store.ownPosts(kind);
    result.sort((a, b) {
      if (sort == HomeListSort.comments) {
        final count = (b.commentCount ?? -1).compareTo(a.commentCount ?? -1);
        if (count != 0) return count;
      } else if (sort == HomeListSort.priority) {
        final firstA = kind == PostKind.prayer
            ? !a.answered
            : a.goalActive(store.now);
        final firstB = kind == PostKind.prayer
            ? !b.answered
            : b.goalActive(store.now);
        if (firstA != firstB) return firstA ? -1 : 1;
      }
      final date = b.createdAt.compareTo(a.createdAt);
      return date == 0 ? a.id.compareTo(b.id) : date;
    });
    return result;
  }

  DateTime? circleActivityAt(AppStore store, Circle circle) {
    if (!ready || !circle.members.contains(store.currentUserId)) return null;
    bool allowed(NotificationOption option, String? person) =>
        (person == null || !store.safety.hides(person)) &&
        store.notifications.allows(
          option,
          circleId: circle.id,
          personId: person,
        );
    final dates = <DateTime>[
      if (circle.adminId != store.currentUserId &&
          circle.pinnedAt != null &&
          store.visiblePin(circle) != null &&
          allowed(NotificationOption.circlePins, circle.adminId))
        circle.pinnedAt!,
      for (final message in store.visibleMessages(circle))
        if (message.authorId != store.currentUserId &&
            allowed(
              message.mentionsUser(store.currentUserId)
                  ? NotificationOption.circleMentions
                  : store.replyTarget(circle, message.replyToId)?.authorId ==
                        store.currentUserId
                  ? NotificationOption.circleReplies
                  : NotificationOption.circleMessages,
              message.authorId,
            ))
          message.createdAt,
      for (final post in store.visiblePosts.where(
        (post) => post.circleIds.contains(circle.id),
      )) ...[
        if (post.authorId != store.currentUserId &&
            allowed(
              post.kind == PostKind.goal
                  ? NotificationOption.circleGoals
                  : NotificationOption.circlePrayers,
              post.authorId,
            ))
          post.activityAt,
        if (post.latestOtherCommentAt != null &&
            allowed(
              NotificationOption.circleComments,
              post.latestOtherCommentAuthorId,
            ))
          post.latestOtherCommentAt!,
      ],
    ]..sort();
    return dates.isEmpty ? null : dates.last;
  }

  bool circleMentionUnread(AppStore store, Circle circle) {
    if (!ready ||
        !circle.members.contains(store.currentUserId) ||
        !store.notifications.allows(
          NotificationOption.badges,
          circleId: circle.id,
        )) {
      return false;
    }
    return store
        .visibleMessages(circle)
        .any(
          (m) =>
              m.authorId != store.currentUserId &&
              m.mentionsUser(store.currentUserId) &&
              store.notifications.allows(
                NotificationOption.circleMentions,
                circleId: circle.id,
                personId: m.authorId,
              ) &&
              unread('circle-${circle.id}', m.createdAt),
        );
  }

  bool circleUnread(AppStore store, Circle circle) {
    if (!store.notifications.allows(
      NotificationOption.badges,
      circleId: circle.id,
    )) {
      return false;
    }
    final at = circleActivityAt(store, circle);
    return at != null && unread('circle-${circle.id}', at);
  }

  bool friendRequestsUnread(AppStore store) =>
      ready &&
      store.notifications.allows(NotificationOption.badges) &&
      store.incomingFriends.any(
        (id) =>
            !store.safety.hides(id) &&
            store.notifications.allows(
              NotificationOption.friendRequests,
              personId: id,
            ) &&
            requestVersions['friend-$id'] != store.friendRequestVersions[id],
      );
  bool circleRequestsUnread(AppStore store) =>
      ready &&
      store.notifications.allows(NotificationOption.badges) &&
      store.invites.any(
        (invite) =>
            !store.safety.hides(invite.fromId) &&
            store.notifications.allows(
              NotificationOption.circleInvites,
              personId: invite.fromId,
              circleId: invite.circleId,
            ) &&
            requestVersions['invite-${invite.circleId}'] != invite.version,
      );
  bool requestsUnread(AppStore store) =>
      friendRequestsUnread(store) || circleRequestsUnread(store);
}
