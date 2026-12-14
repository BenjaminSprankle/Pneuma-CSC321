// Private, per-account feedback. Integer units represent tenths of a point.
class FeedFeedback {
  const FeedFeedback({
    required this.tags,
    this.commentId,
    this.skipped = false,
  });
  final List<String> tags;
  final String? commentId;
  final bool skipped;

  Map<String, dynamic> toData() => {
    'tags': tags,
    'commentId': commentId,
    'skipped': skipped,
  };

  factory FeedFeedback.fromData(Map<String, dynamic> data) => FeedFeedback(
    tags: List<String>.from(data['tags']),
    commentId: data['commentId'] as String?,
    skipped: data['skipped'] == true,
  );
}

class FeedPreferences {
  static const likeWeight = 5;
  static const commentWeight = 5;
  static const skipWeight = -1;
  final Map<String, List<String>> likes = {};
  final Map<String, FeedFeedback> feedback = {};

  Map<String, int> get tagScores {
    final scores = <String, int>{};
    void add(List<String> tags, int weight) {
      for (final tag in tags.toSet()) {
        scores[tag] = (scores[tag] ?? 0) + weight;
      }
    }

    for (final tags in likes.values) {
      add(tags, likeWeight);
    }
    for (final entry in feedback.entries) {
      final signal = entry.value;
      if (signal.commentId != null) {
        add(signal.tags, commentWeight);
      } else if (signal.skipped && !likes.containsKey(entry.key)) {
        add(signal.tags, skipWeight);
      }
    }
    return scores;
  }

  bool engaged(String postId) =>
      likes.containsKey(postId) || feedback[postId]?.commentId != null;
}
