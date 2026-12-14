import 'package:cloud_firestore/cloud_firestore.dart';

import 'app_store.dart';

typedef PostDeletionData = Map<String, dynamic>;

// Keep the parent and its lock until every known child has been removed.
// This also allows a later session to resume an interrupted deletion.
class PostDeletion {
  PostDeletion({required this.db, required this.authorId});
  final FirebaseFirestore db;
  final String authorId;
  static const server = GetOptions(source: Source.server);

  Future<void> run(
    DocumentReference<PostDeletionData> post, {
    bool expiredPrayerOnly = false,
  }) async {
    final exists = await db.runTransaction((transaction) async {
      final snapshot = await transaction.get(post);
      if (!snapshot.exists) return false;
      if (snapshot.data()!['authorId'] != authorId) {
        throw StateError('You can only delete your own posts.');
      }
      if (expiredPrayerOnly) {
        // Re-read in the same transaction as the deletion lock. A toggle to
        // Always from another tab must cancel cleanup, even with a stale model.
        final data = snapshot.data()!;
        final amount = data['prayerDuration'];
        final createdAt = data['createdAt'];
        final unit = PrayerDurationUnit.fromStorage(data['prayerDurationUnit']);
        if (data['kind'] != 'prayer' ||
            amount is! int ||
            amount < 1 ||
            amount > 12 ||
            createdAt is! Timestamp ||
            DateTime.now().isBefore(
              createdAt.toDate().add(Duration(days: amount * unit.spanDays)),
            )) {
          return false;
        }
      }
      if (snapshot.data()?['deleting'] != true) {
        transaction.update(post, {'deleting': true});
      }
      return true;
    });
    if (!exists) return;
    for (final child in ['comments', 'updates', 'checkIns', 'likes']) {
      while (true) {
        final page = await post.collection(child).limit(50).get(server);
        if (page.docs.isEmpty) break;
        final batch = db.batch();
        for (final doc in page.docs) {
          if (child == 'likes') {
            // Remove both halves together so an interruption cannot strand
            // another user's private interest index. No preference reads.
            batch.delete(db.doc('users/${doc.id}/likes/${post.id}'));
          }
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
    await post.delete();
  }
}
