import 'dart:math';

// Keep a visit stable while likes, comments, and realtime data change ranking.
// Each fifth, sixth, or seventh item is drawn from the remaining candidate pool.
class FeedOrder<T> {
  FeedOrder({required this.id, Random? random}) : _random = random ?? Random() {
    _untilDiscovery = 5 + _random.nextInt(3);
  }
  final String Function(T) id;
  final Random _random;
  final List<String> _ids = [];
  late int _untilDiscovery;

  List<T> update(List<T> ranked) {
    final available = {for (final item in ranked) id(item): item};
    // Remove hidden/deleted items immediately, retaining the order of survivors.
    _ids.removeWhere((key) => !available.containsKey(key));
    final existing = _ids.toSet();
    final remaining = available.keys
        .where((key) => !existing.contains(key))
        .toList();
    while (remaining.isNotEmpty) {
      final discovery = --_untilDiscovery == 0;
      final index = discovery ? _random.nextInt(remaining.length) : 0;
      final key = remaining.removeAt(index);
      _ids.add(key);
      if (discovery) {
        _untilDiscovery = 5 + _random.nextInt(3);
      }
    }
    return [for (final key in _ids) available[key]!];
  }
}
