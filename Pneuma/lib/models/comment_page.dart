import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'app_store.dart';

// Owned by an open detail screen. Keep only a live window and one history page.
class CommentPage extends ChangeNotifier {
  CommentPage(Query<Map<String, dynamic>> comments, {this.onDispose})
    : _query = comments
          .orderBy('createdAt', descending: true)
          .orderBy(FieldPath.documentId, descending: true) {
    _subscription = _query.limit(pageSize + 1).snapshots().listen(
      (snapshot) {
        if (_closed || snapshot.metadata.hasPendingWrites) return;
        _head = snapshot.docs;
        if (latest) {
          _page = _head.take(pageSize).toList();
          hasOlder = _head.length > pageSize;
          loading = false;
        }
        notifyListeners();
      },
      onError: (Object _) =>
          close('Comments are unavailable. Reopen the post to retry.'),
    );
  }

  static const pageSize = 30;
  final Query<Map<String, dynamic>> _query;
  final VoidCallback? onDispose;
  late final StreamSubscription<QuerySnapshot<Map<String, dynamic>>>
  _subscription;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _head = [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _page = [];
  bool _closed = false;
  int _generation = 0;
  bool latest = true;
  bool loading = true;
  bool hasOlder = false;
  String? error;

  // Each page is displayed oldest first; timestamps and IDs provide stable ties.
  List<Comment> get comments =>
      _page.reversed.where((doc) => !_deleted.contains(doc.id)).map((doc) {
        final data = doc.data();
        return Comment(
          data['authorId'],
          data['text'],
          (data['createdAt'] as Timestamp).toDate(),
          id: doc.id,
          moderated: data['moderated'] == true,
        );
      }).toList();

  void showLatest() {
    if (_closed) return;
    _generation++;
    latest = true;
    loading = false;
    error = null;
    _page = _head.take(pageSize).toList();
    hasOlder = _head.length > pageSize;
    notifyListeners();
  }

  Future<void> older() => _load(older: true);
  Future<void> newer() => _load(older: false);

  // Called only after a deletion succeeds; history keeps its existing cursors.
  final Set<String> _deleted = {};
  void removeComment(String id) {
    if (_closed) return;
    _deleted.add(id);
    notifyListeners();
  }

  Future<void> _load({required bool older}) async {
    if (_closed || loading || _page.isEmpty || (older && !hasOlder)) return;
    final generation = ++_generation;
    final query = older
        ? _query.startAfterDocument(_page.last).limit(pageSize + 1)
        : _query.endBeforeDocument(_page.first).limitToLast(pageSize + 1);
    loading = true;
    error = null;
    notifyListeners();
    try {
      final snapshot = await query.get(const GetOptions(source: Source.server));
      if (_closed || generation != _generation) return;
      if (snapshot.docs.isEmpty) {
        if (older) {
          hasOlder = false;
        } else {
          showLatest();
        }
      } else {
        latest = false;
        _page = older
            ? snapshot.docs.take(pageSize).toList()
            : snapshot.docs
                  .skip((snapshot.docs.length - pageSize).clamp(0, 1))
                  .toList();
        hasOlder = older ? snapshot.docs.length > pageSize : true;
      }
    } on FirebaseException catch (failure) {
      if (_closed || generation != _generation) return;
      if (failure.code == 'permission-denied') {
        close('Comments are no longer available.');
        return;
      }
      error = 'Comments could not be loaded. Try again.';
    } finally {
      if (!_closed && generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  // Revocation/deletion clears both windows and prevents late reads restoring them.
  void close([String? message]) {
    if (_closed) return;
    _closed = true;
    _generation++;
    _subscription.cancel();
    _head = [];
    _page = [];
    loading = false;
    hasOlder = false;
    error = message;
    notifyListeners();
  }

  @override
  void dispose() {
    close();
    onDispose?.call();
    super.dispose();
  }
}
