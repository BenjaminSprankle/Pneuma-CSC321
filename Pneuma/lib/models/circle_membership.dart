import 'package:cloud_firestore/cloud_firestore.dart';

typedef MembershipData = Map<String, dynamic>;

class CircleMembership {
  CircleMembership({required this.db, required this.actorId});
  final FirebaseFirestore db;
  final String actorId;

  Future<void> remove(
    DocumentReference<MembershipData> circle,
    String memberId,
  ) async {
    // Only participant-filtered invitation queries are allowed. One canonical
    // invitation can match this Circle/member; remove it with membership so a
    // pending invitation cannot retain access to a private Circle after removal.
    var query = db
        .collection('circleInvites')
        .where('circleId', isEqualTo: circle.id)
        .where('toId', isEqualTo: memberId);
    if (memberId != actorId) query = query.where('fromId', isEqualTo: actorId);
    final invitations = await query.get(
      const GetOptions(source: Source.server),
    );
    final matching = invitations.docs.where(
      (doc) =>
          doc.data()['circleId'] == circle.id && doc.data()['toId'] == memberId,
    );
    await db.runTransaction((transaction) async {
      final snapshot = await transaction.get(circle);
      if (!snapshot.exists) throw StateError('This group is unavailable.');
      final data = snapshot.data()!;
      if (memberId == data['adminId']) {
        throw StateError('The group creator must remain its admin.');
      }
      if (actorId != memberId && actorId != data['adminId']) {
        throw StateError('Only the group admin can kick a member.');
      }
      final members = List<String>.from(data['memberIds']);
      if (!members.contains(memberId)) return;
      members.removeWhere((id) => id == memberId);
      final access = Map<String, dynamic>.from(data['access'])
        ..remove(memberId);
      transaction.update(circle, {'memberIds': members, 'access': access});
      transaction.set(db.doc('memberships/$memberId'), {
        'circleIds': FieldValue.arrayRemove([circle.id]),
        'removedCircleId': circle.id,
      }, SetOptions(merge: true));
      for (final invite in matching) {
        transaction.delete(invite.reference);
      }
    });
  }
}
