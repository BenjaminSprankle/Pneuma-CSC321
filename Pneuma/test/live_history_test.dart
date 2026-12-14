// SDK-interface doubles let these tests observe queries without Firebase access.
// ignore_for_file: subtype_of_sealed_class
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/models/live_history.dart';

typedef Data = Map<String, dynamic>;

class Metadata implements SnapshotMetadata {
  Metadata({this.isFromCache = false});
  @override
  final bool isFromCache;
  @override
  bool get hasPendingWrites => false;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Doc implements QueryDocumentSnapshot<Data> {
  Doc(this.id);
  @override
  final String id;
  @override
  Data data() => {'text': id};
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Snapshot implements QuerySnapshot<Data> {
  Snapshot(this.docs, {bool cached = false})
    : metadata = Metadata(isFromCache: cached);
  @override
  final List<QueryDocumentSnapshot<Data>> docs;
  @override
  final SnapshotMetadata metadata;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class Fixture {
  final limits = <int>[];
  final streams = <int, StreamController<QuerySnapshot<Data>>>{};
  final allStreams = <StreamController<QuerySnapshot<Data>>>[];
  void emit(int limit, int total, {bool cached = false}) {
    final first = (total - limit).clamp(0, total);
    streams[limit]!.add(
      Snapshot([
        for (var i = first; i < total; i++)
          Doc('m${i.toString().padLeft(3, '0')}'),
      ], cached: cached),
    );
  }

  Future<void> close() async {
    for (final stream in allStreams) {
      await stream.close();
    }
  }
}

class TestQuery implements Query<Data> {
  TestQuery(this.fixture, [this.windowSize = 0]);
  final Fixture fixture;
  final int windowSize;
  @override
  Query<Data> orderBy(Object field, {bool descending = false}) => this;
  @override
  Query<Data> limitToLast(int value) {
    fixture.limits.add(value);
    return TestQuery(fixture, value);
  }

  @override
  Stream<QuerySnapshot<Data>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    final stream = StreamController<QuerySnapshot<Data>>.broadcast();
    fixture.streams[windowSize] = stream;
    fixture.allStreams.add(stream);
    return stream.stream;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> tick() => Future<void>.delayed(Duration.zero);
void main() {
  test(
    'only explicit loads expand newest 50 to 100, then the older remainder',
    () async {
      final fixture = Fixture();
      var shown = <String>[];
      final history = LiveHistory(
        TestQuery(fixture),
        onData: (docs) => shown = docs.map((d) => d.id).toList(),
        onChanged: () {},
        onError: (_) {},
        onSubscription: (_) {},
      );
      fixture.emit(50, 125);
      await tick();
      expect(shown.length, 50);
      expect(shown.first, 'm075');
      expect(fixture.limits, [50]);
      final more = history.loadMore();
      await history
          .loadMore(); // Concurrent clicks cannot request another page.
      fixture.emit(100, 125);
      await more;
      expect(shown.length, 100);
      expect(shown.first, 'm025');
      final last = history.loadMore();
      fixture.emit(150, 125);
      await last;
      expect(shown.length, 125);
      expect(history.hasMore, false);
      await history.loadMore();
      expect(fixture.limits, [50, 100, 150]);
      history.dispose();
      await fixture.close();
    },
  );
  test(
    'a partial cache does not complete an older-history server request',
    () async {
      final fixture = Fixture();
      var shown = 0;
      final history = LiveHistory(
        TestQuery(fixture),
        onData: (docs) => shown = docs.length,
        onChanged: () {},
        onError: (_) {},
        onSubscription: (_) {},
      );
      fixture.emit(50, 120);
      await tick();
      final more = history.loadMore();
      fixture.emit(100, 50, cached: true);
      await tick();
      expect(history.loading, true);
      expect(shown, 50);
      fixture.emit(100, 120);
      await more;
      expect(shown, 100);
      expect(history.loading, false);
      history.dispose();
      await fixture.close();
    },
  );
  test(
    'failed expansion keeps the previous window and permits retry',
    () async {
      final fixture = Fixture();
      var shown = 0;
      final history = LiveHistory(
        TestQuery(fixture),
        onData: (docs) => shown = docs.length,
        onChanged: () {},
        onError: (_) {},
        onSubscription: (_) {},
      );
      fixture.emit(50, 100);
      await tick();
      final more = history.loadMore();
      fixture.streams[100]!.addError(StateError('offline'));
      await more;
      expect(shown, 50);
      expect(history.error, isNotNull);
      expect(history.loading, false);
      expect(fixture.limits, [50, 100, 50]);
      final retry = history.loadMore();
      fixture.emit(100, 100);
      await retry;
      expect(shown, 100);
      history.dispose();
      await fixture.close();
    },
  );
  test(
    'revocation/disposal closes pending requests and ignores late data',
    () async {
      final fixture = Fixture();
      var deliveries = 0;
      final history = LiveHistory(
        TestQuery(fixture),
        onData: (_) => deliveries++,
        onChanged: () {},
        onError: (_) {},
        onSubscription: (_) {},
      );
      fixture.emit(50, 100);
      await tick();
      final more = history.loadMore();
      history.dispose();
      fixture.emit(100, 100);
      await more;
      await tick();
      expect(deliveries, 1);
      expect(history.hasMore, false);
      await history.loadMore();
      expect(fixture.limits, [50, 100]);
      await fixture.close();
    },
  );
}
