// Delete app records before deleting Auth, so an interrupted cleanup can be retried.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'post_deletion.dart';

typedef DeletionData = Map<String, dynamic>;

class AccountDeletion {
  AccountDeletion({required this.db, required this.user});
  final FirebaseFirestore db;
  final User user;
  static const server = GetOptions(source: Source.server);

  Future<void> run(
    String password, {
    required Future<void> Function() onStarted,
    required void Function(String) onProgress,
  }) async {
    final email = user.email;
    if (email == null) throw StateError('An email account is required.');
    final credential = EmailAuthProvider.credential(
      email: email,
      password: password,
    );
    onProgress('Confirming your password…');
    await user.reauthenticateWithCredential(credential);

    final receipt = db.doc('accountDeletions/${user.uid}');
    final existing = await receipt.get(server);
    if (!existing.exists) {
      await receipt.set({
        'createdAt': FieldValue.serverTimestamp(),
        'state': 'started',
      });
    }
    await onStarted();
    if (existing.data()?['state'] == 'finished') {
      onProgress('Removing your sign-in account…');
      await user.delete();
      return;
    }

    onProgress('Locking your Circles for deletion…');
    // Freeze destinations before scanning shared posts/chat. The flag is on
    // each Circle so five-destination sharing stays within rules read limits.
    final ownedCircles = await db
        .collection('circles')
        .where('adminId', isEqualTo: user.uid)
        .get(server);
    for (final circle in ownedCircles.docs) {
      await circle.reference.update({'deleting': true});
    }

    onProgress('Deleting your comments and messages…');
    for (final name in ['comments', 'messages']) {
      await deleteQuery(
        db.collectionGroup(name).where('authorId', isEqualTo: user.uid),
      );
    }
    onProgress('Deleting friend requests and invitations…');
    await deleteQuery(
      db
          .collection('friendships')
          .where('participantIds', arrayContains: user.uid),
    );
    await deleteQuery(
      db.collection('circleInvites').where('fromId', isEqualTo: user.uid),
    );
    await deleteQuery(
      db.collection('circleInvites').where('toId', isEqualTo: user.uid),
    );

    onProgress('Deleting your likes, prayers, and goals…');
    try {
      await deleteQuery(db.collection('users/${user.uid}/feedFeedback'));
    } on FirebaseException catch (error) {
      // Older rules never allowed this collection to be created.
      if (error.code != 'permission-denied') rethrow;
    }
    await deleteQuery(db.collection('users/${user.uid}/activityReads'));
    await deleteQuery(db.collection('users/${user.uid}/prayerFollows'));
    try {
      await deleteQuery(db.collection('users/${user.uid}/preferences'));
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') rethrow;
    }
    try {
      await deleteQuery(db.collection('users/${user.uid}/notifications'));
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied') rethrow;
    }
    await deleteQuery(
      db.collection('users/${user.uid}/likes'),
      delete: (doc) async {
        await db.doc('posts/${doc.id}/likes/${user.uid}').delete();
        await doc.reference.delete();
      },
    );
    await deleteQuery(
      db.collection('posts').where('authorId', isEqualTo: user.uid),
      delete: (doc) => deletePost(doc.reference),
    );

    onProgress('Deleting your Circles and their chat…');
    // Read the Circle again after each transaction; completed member removals
    // disappear from its member list and are not repeated after an interruption.
    final circles = await db
        .collection('circles')
        .where('memberIds', arrayContains: user.uid)
        .get(server);
    for (final circle in circles.docs) {
      if (circle.data()['adminId'] == user.uid) {
        await _deleteCircle(circle.reference);
      } else {
        await _removeMember(circle.reference, user.uid);
      }
    }

    onProgress('Removing your block settings…');
    await deleteQuery(
      db.collection('blocks').where('blockerId', isEqualTo: user.uid),
    );
    await deleteQuery(
      db.collection('blocks').where('blockedId', isEqualTo: user.uid),
    );
    await db.doc('communityAcceptances/${user.uid}').delete();
    await db.doc('reportQuotas/${user.uid}').delete();

    onProgress('Removing your profile and sign-in account…');
    // Reauthenticate again before the final Auth operation if cleanup was long.
    await user.reauthenticateWithCredential(credential);
    for (final path in [
      'profiles/${user.uid}',
      'memberships/${user.uid}',
      'users/${user.uid}',
    ]) {
      await db.doc(path).delete();
    }
    // Retain only UID, start time, and completion state. Rules use this receipt
    // to deny old sessions after Auth deletion, even before their tokens expire.
    await receipt.update({'state': 'finished'});
    await user.delete();
  }

  Future<void> deleteQuery(
    Query<DeletionData> query, {
    Future<void> Function(QueryDocumentSnapshot<DeletionData>)? delete,
  }) async {
    while (true) {
      final page = await query.limit(50).get(server);
      if (page.docs.isEmpty) return;
      for (final doc in page.docs) {
        if (delete == null) {
          await doc.reference.delete();
        } else {
          await delete(doc);
        }
      }
    }
  }

  Future<void> deletePost(DocumentReference<DeletionData> post) async {
    await PostDeletion(db: db, authorId: user.uid).run(post);
  }

  Future<void> _deleteCircle(DocumentReference<DeletionData> circle) async {
    // Frozen Circles reject joins and new destinations. Other authors' posts
    // keep their remaining destinations.
    await deleteQuery(
      db.collection('posts').where('circleIds', arrayContains: circle.id),
      delete: (post) => post.reference.update({
        'circleIds': FieldValue.arrayRemove([circle.id]),
      }),
    );
    await deleteQuery(circle.collection('messages'));
    while (true) {
      final snapshot = await circle.get(server);
      if (!snapshot.exists) return;
      final members = List<String>.from(snapshot.data()!['memberIds']);
      final others = members.where((id) => id != user.uid);
      if (others.isEmpty) break;
      await _removeMember(circle, others.first);
    }
    // Keep the owner in the Circle until its parent is deleted, so a retry can
    // still find it. Their own membership index is removed at the final stage.
    await circle.delete();
  }

  Future<void> _removeMember(
    DocumentReference<DeletionData> circle,
    String member,
  ) async {
    await db.runTransaction((transaction) async {
      final snapshot = await transaction.get(circle);
      if (!snapshot.exists) return;
      final data = snapshot.data()!;
      final members = List<String>.from(data['memberIds']);
      if (!members.contains(member)) return;
      members.removeWhere((id) => id == member);
      final access = Map<String, dynamic>.from(data['access'])..remove(member);
      transaction.update(circle, {'memberIds': members, 'access': access});
      transaction.set(db.doc('memberships/$member'), {
        'circleIds': FieldValue.arrayRemove([circle.id]),
        'removedCircleId': circle.id,
      }, SetOptions(merge: true));
    });
  }
}
