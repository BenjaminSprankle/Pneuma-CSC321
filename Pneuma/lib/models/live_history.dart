import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

// One bounded live window. Only an explicit Load more expands it by 50.
// Keeping a live window also keeps loaded history current after moderation.
class LiveHistory {
  LiveHistory(
    Query<Map<String, dynamic>> query, {
    required this.onData,
    required this.onChanged,
    required this.onError,
    required this.onSubscription,
  }) : _query = query.orderBy('createdAt').orderBy(FieldPath.documentId) {
    _listen();
  }
  static const pageSize = 50;
  final Query<Map<String, dynamic>> _query;
  final void Function(List<QueryDocumentSnapshot<Map<String, dynamic>>>) onData;
  final void Function() onChanged;
  final void Function(Object) onError;
  final void Function(StreamSubscription<dynamic>) onSubscription;
  StreamSubscription<dynamic>? _subscription;
  Completer<void>? _pending;
  int _generation = 0;
  int _limit = pageSize;
  bool _closed = false;
  bool hasMore = false;
  bool loading = false;
  String? error;

  void _listen([Completer<void>? ready]) {
    final generation = ++_generation;
    _subscription?.cancel();
    _subscription = _query
        .limitToLast(_limit)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (_closed ||
                generation != _generation ||
                snapshot.metadata.hasPendingWrites)
              return;
            // A cached partial page must not finish an expanded server request.
            if (ready != null && snapshot.metadata.isFromCache) return;
            try {
              hasMore = snapshot.docs.length == _limit;
              if (!snapshot.metadata.isFromCache) {
                loading = false;
                error = null;
              }
              onData(snapshot.docs);
              onChanged();
              if (!snapshot.metadata.isFromCache &&
                  ready != null &&
                  !ready.isCompleted) {
                ready.complete();
              }
            } catch (failure) {
              if (ready != null && !ready.isCompleted)
                ready.completeError(failure);
              onError(failure);
            }
          },
          onError: (Object failure) {
            if (_closed || generation != _generation) return;
            if (ready != null && !ready.isCompleted)
              ready.completeError(failure);
            onError(failure);
          },
        );
    onSubscription(_subscription!);
  }

  Future<void> loadMore() async {
    if (_closed || loading || !hasMore) return;
    final previous = _limit;
    _limit += pageSize;
    loading = true;
    error = null;
    onChanged();
    final ready = Completer<void>();
    _pending = ready;
    _listen(ready);
    final generation = _generation;
    try {
      await ready.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      if (_closed || generation != _generation) return;
      _limit = previous;
      loading = false;
      error = 'Unable to load older items. Please try again.';
      _listen();
      onChanged();
    } finally {
      if (_pending == ready) _pending = null;
    }
  }

  void dispose() {
    _closed = true;
    _generation++;
    _subscription?.cancel();
    hasMore = false;
    loading = false;
    if (_pending?.isCompleted == false) _pending!.complete();
    _pending = null;
  }
}
