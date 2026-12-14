import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'app_store.dart';

class OwnComment {
  OwnComment(this.postId, this.comment);
  final String postId;
  final Comment comment;
}

// Account-only, on-demand pages. Reuses the existing authorId group index.
class OwnCommentPage extends ChangeNotifier {
  OwnCommentPage(this._query) {
    load();
  }
  final Query<Map<String, dynamic>> _query;
  static const pageSize = 30;
  List<OwnComment> comments = [];
  QueryDocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool loading = false;
  bool hasMore = false;
  String? error;
  bool _closed = false;

  Future<void> load({bool next = false}) async {
    if (_closed || loading || (next && !hasMore)) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final query = next && _cursor != null
          ? _query.startAfterDocument(_cursor!)
          : _query;
      final snapshot = await query
          .limit(pageSize + 1)
          .get(const GetOptions(source: Source.server));
      if (_closed) return;
      final docs = snapshot.docs.take(pageSize).toList();
      comments = docs.map((doc) {
        final data = doc.data();
        return OwnComment(
          doc.reference.parent.parent!.id,
          Comment(
            data['authorId'],
            data['text'],
            (data['createdAt'] as Timestamp).toDate(),
            id: doc.id,
            moderated: data['moderated'] == true,
          ),
        );
      }).toList();
      _cursor = docs.isEmpty ? null : docs.last;
      hasMore = snapshot.docs.length > pageSize;
    } catch (_) {
      if (!_closed) error = 'Your comments could not be loaded. Try again.';
    } finally {
      if (!_closed) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void remove(OwnComment item) {
    comments.removeWhere(
      (c) => c.postId == item.postId && c.comment.id == item.comment.id,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
