import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

const communityRulesVersion = '2026-10-02';

// Called only after the signup form's adult/terms checkbox was validated.
// Keep the first receipt unchanged if a later signup step needs a retry.
Future<void> recordSignupAcceptance(
  FirebaseFirestore db,
  String userId,
) => db.runTransaction((transaction) async {
  final ref = db.doc('communityAcceptances/$userId');
  if ((await transaction.get(ref)).exists) return;
  transaction.set(ref, {
    'version': communityRulesVersion,
    'acceptedAt': FieldValue.serverTimestamp(),
    'adult': true,
  });
});

const reportCategories = <String, String>{
  'spam': 'Spam or scams',
  'harassment': 'Harassment or bullying',
  'hate': 'Hate or discrimination',
  'sexual': 'Sexual content',
  'child_safety': 'Child abuse or exploitation',
  'violence': 'Violence or threats',
  'self_harm': 'Self-harm or suicide',
  'privacy': 'Sharing private information',
  'impersonation': 'Impersonation',
  'other': 'Other',
};

// Keep this expression identical to safeText() in firestore.rules. This is a
// baseline English text filter; reports and human review cover its blind spots.
const prohibitedTextPattern =
    r'(^|[^a-z0-9])(fuck|fucking|motherfucker|nigger|faggot|kill[\s_]+yourself|i[\s_]+will[\s_]+kill[\s_]+you|send[\s_]+nudes|child[\s_]+porn)([^a-z0-9]|$)';
final _prohibitedText = RegExp(prohibitedTextPattern, caseSensitive: false);
String? contentError(String text) => _prohibitedText.hasMatch(text)
    ? 'Please revise this text to follow the Community Rules. Contact support if the filter made a mistake.'
    : null;
void requireSafeText(Iterable<String> texts) {
  for (final text in texts) {
    final error = contentError(text);
    if (error != null) throw StateError(error);
  }
}

enum ReportKind { post, comment, message, profile, update }

class ReportTarget {
  const ReportTarget(this.kind, this.id, {this.parentId = ''});
  final ReportKind kind;
  final String id;
  final String parentId;
  String get path => switch (kind) {
    ReportKind.post => 'posts/$id',
    ReportKind.profile => 'profiles/$id',
    ReportKind.comment => 'posts/$parentId/comments/$id',
    ReportKind.update => 'posts/$parentId/updates/$id',
    ReportKind.message => 'circles/$parentId/messages/$id',
  };
  void validate() {
    bool segment(String s) =>
        s.isNotEmpty &&
        s.length <= 128 &&
        !s.contains('/') &&
        s != '.' &&
        s != '..';
    if (!segment(id) ||
        ((kind == ReportKind.post || kind == ReportKind.profile)
            ? parentId.isNotEmpty
            : !segment(parentId))) {
      throw ArgumentError('Invalid report target.');
    }
  }
}

class CommunityReport {
  CommunityReport(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;
  ReportTarget get target => ReportTarget(
    ReportKind.values.byName(data['kind']),
    data['targetId'],
    parentId: data['parentId'],
  );
}

// The signed-in client never grants itself moderator access. Firestore checks
// the server-issued custom claim on every privileged read and write.
class CommunitySafety extends ChangeNotifier {
  CommunitySafety({required this.db, required this.userId});
  final FirebaseFirestore db;
  final String userId;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Set<String> blocked = {};
  final Set<String> blockedBy = {};
  bool ready = false;
  bool isModerator = false;
  bool restricted = false;
  String? restrictionReason;
  String? error;
  bool _closed = false;
  bool hides(String id) =>
      id != userId && (blocked.contains(id) || blockedBy.contains(id));
  bool get canPost => ready && !restricted;

  Future<void> start({required bool moderator}) async {
    if (_closed) return;
    isModerator = moderator;
    final loaded = <String>{};
    void watch(
      String key,
      Query<Map<String, dynamic>> query,
      void Function(QuerySnapshot<Map<String, dynamic>>) apply,
    ) {
      _subscriptions.add(
        query
            .snapshots(includeMetadataChanges: true)
            .listen(
              (s) {
                if (_closed ||
                    s.metadata.hasPendingWrites ||
                    s.metadata.isFromCache) {
                  return;
                }
                apply(s);
                loaded.add(key);
                ready = loaded.length == 3;
                error = null;
                notifyListeners();
              },
              onError: (Object e) {
                if (_closed) return;
                loaded.remove(key);
                ready = false;
                error =
                    'Community safety is unavailable. Check your connection and try again.';
                notifyListeners();
              },
            ),
      );
    }

    watch(
      'blocks',
      db.collection('blocks').where('blockerId', isEqualTo: userId),
      (s) {
        blocked
          ..clear()
          ..addAll(s.docs.map((d) => d.data()['blockedId'] as String));
      },
    );
    watch(
      'blockedBy',
      db.collection('blocks').where('blockedId', isEqualTo: userId),
      (s) {
        blockedBy
          ..clear()
          ..addAll(s.docs.map((d) => d.data()['blockerId'] as String));
      },
    );
    watch(
      'restriction',
      db
          .collection('accountRestrictions')
          .where(FieldPath.documentId, isEqualTo: userId),
      (s) {
        final data = s.docs.firstOrNull?.data();
        restricted = data?['active'] == true;
        restrictionReason = restricted ? (data?['reason'] as String?) : null;
      },
    );
  }

  void requirePosting() {
    if (!canPost) {
      throw StateError(
        restricted
            ? 'Your posting access is restricted. Contact support to appeal.'
            : 'Community safety is unavailable. Check your connection and try again.',
      );
    }
  }

  Future<void> setBlocked(String other, bool block) async {
    if (!ready || other == userId) throw StateError('Blocking is unavailable.');
    final ref = db.doc('blocks/${userId}_$other');
    if (!block) {
      await ref.delete();
      return;
    }
    // Save the block and remove either friendship in one atomic transaction.
    await db.runTransaction((t) async {
      final existing = await t.get(ref);
      final a = db.doc('friendships/${userId}_$other');
      final b = db.doc('friendships/${other}_$userId');
      final first = await t.get(a);
      final second = await t.get(b);
      if (!existing.exists) {
        t.set(ref, {
          'blockerId': userId,
          'blockedId': other,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      if (first.exists) t.delete(a);
      if (second.exists) t.delete(b);
    });
  }

  Future<String> submitReport(
    ReportTarget target,
    String category,
    String explanation, {
    String? reportId,
  }) async {
    target.validate();
    final note = explanation.trim();
    if (!ready ||
        !reportCategories.containsKey(category) ||
        note.isEmpty ||
        note.length > 1000) {
      throw ArgumentError(
        'Choose a category and explain it in 1–1000 characters.',
      );
    }
    final ref = reportId == null
        ? db.collection('reports').doc()
        : db.doc('reports/$reportId');
    await db.runTransaction((t) async {
      // Reusing this dialog's ID makes a retry after an uncertain response safe.
      if ((await t.get(ref)).exists) return;
      final quota = db.doc('reportQuotas/$userId');
      await t.get(quota);
      final source = await t.get(db.doc(target.path));
      if (!source.exists || source.data()?['moderated'] == true) {
        throw StateError('This content is no longer available.');
      }
      final data = source.data()!;
      final author = target.kind == ReportKind.profile
          ? target.id
          : target.kind == ReportKind.update
          ? ((await t.get(
              db.doc('posts/${target.parentId}'),
            )).data()?['authorId'])
          : data['authorId'];
      t.set(quota, {
        'lastAt': FieldValue.serverTimestamp(),
        'reportId': ref.id,
      });
      t.set(ref, {
        'reporterId': userId,
        'kind': target.kind.name,
        'targetId': target.id,
        'parentId': target.parentId,
        'targetAuthorId': author,
        'category': category,
        'explanation': note,
        'title': data['title'] ?? data['name'] ?? '',
        'text': data['description'] ?? data['bio'] ?? data['text'] ?? '',
        'createdAt': FieldValue.serverTimestamp(),
        'status': 'open',
      });
    });
    return ref.id;
  }

  // Page by document ID: no new compound index or unbounded report listener.
  Future<QuerySnapshot<Map<String, dynamic>>> reports({
    bool resolved = false,
    DocumentSnapshot<Map<String, dynamic>>? after,
  }) {
    Query<Map<String, dynamic>> query = db
        .collection('reports')
        .where('status', isEqualTo: resolved ? 'resolved' : 'open')
        .orderBy(FieldPath.documentId)
        .limit(25);
    if (after != null) query = query.startAfterDocument(after);
    return query.get(const GetOptions(source: Source.server));
  }

  Future<void> moderate(
    CommunityReport report,
    String decision,
    String reason, {
    required Map<String, dynamic>? reviewedContent,
  }) async {
    if (!isModerator ||
        !ready ||
        restricted ||
        reason.trim().isEmpty ||
        reason.length > 1000 ||
        ![
          'remove',
          'remove_restrict',
          'restrict',
          'restore',
          'dismiss',
        ].contains(decision)) {
      throw StateError('Choose a moderation action and record a reason.');
    }
    final reportRef = db.doc('reports/${report.id}');
    final action = db.collection('moderationActions').doc();
    await db.runTransaction((t) async {
      final latest = await t.get(reportRef);
      if (latest.data()?['status'] != report.data['status'] ||
          latest.data()?['actionId'] != report.data['actionId']) {
        throw StateError('Another moderator already resolved this report.');
      }
      final current = CommunityReport(report.id, latest.data()!);
      final source = ['remove', 'remove_restrict'].contains(decision)
          ? await t.get(db.doc(current.target.path))
          : null;
      if (source != null) {
        final currentContent = source.data();
        for (final field in [
          'title',
          'description',
          'name',
          'bio',
          'text',
          'moderated',
        ]) {
          if (currentContent?[field] != reviewedContent?[field]) {
            throw StateError(
              'The content changed. Reload it before removing it.',
            );
          }
        }
      }
      final targetAuthor = current.data['targetAuthorId'] as String;
      t.set(action, {
        'reportId': report.id,
        'targetPath': current.target.path,
        'targetAuthorId': targetAuthor,
        'decision': decision,
        'reason': reason.trim(),
        'moderatorId': userId,
        'createdAt': FieldValue.serverTimestamp(),
      });
      t.update(reportRef, {
        'status': 'resolved',
        'decision': decision,
        'note': reason.trim(),
        'moderatorId': userId,
        'resolvedAt': FieldValue.serverTimestamp(),
        'actionId': action.id,
      });
      if (source?.exists == true) {
        t.update(source!.reference, switch (current.target.kind) {
          ReportKind.post => {
            'title': '[Removed by moderation]',
            'description': '',
            'tags': <String, bool>{},
            'moderated': true,
            'moderationActionId': action.id,
          },
          ReportKind.profile => {
            'name': 'Member',
            'bio': '',
            'moderationActionId': action.id,
          },
          _ => {
            'text': '[Removed by moderation]',
            'moderated': true,
            'moderationActionId': action.id,
          },
        });
      }
      if (['restrict', 'remove_restrict', 'restore'].contains(decision)) {
        if (targetAuthor == userId) {
          throw StateError('Ask another moderator to review your own account.');
        }
        t.set(db.doc('accountRestrictions/$targetAuthor'), {
          'active': decision != 'restore',
          'reason': reason.trim(),
          'moderatorId': userId,
          'updatedAt': FieldValue.serverTimestamp(),
          'actionId': action.id,
        });
      }
    });
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> currentContent(
    ReportTarget target,
  ) => db.doc(target.path).get(const GetOptions(source: Source.server));

  @override
  void dispose() {
    _closed = true;
    ready = false;
    blocked.clear();
    blockedBy.clear();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
