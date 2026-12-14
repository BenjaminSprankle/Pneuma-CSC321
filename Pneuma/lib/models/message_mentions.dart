const maxMessageMentions = 5;

// Offsets are Dart/Flutter UTF-16 positions in the stored message text.
class MessageMention {
  const MessageMention({
    required this.userId,
    required this.start,
    required this.end,
  });
  final String userId;
  final int start;
  final int end;
  Map<String, dynamic> toData() => {
    'userId': userId,
    'start': start,
    'end': end,
  };
  bool validFor(String text) =>
      userId.isNotEmpty &&
      start >= 0 &&
      end > start + 1 &&
      end <= text.length &&
      text.substring(start, end).startsWith('@') &&
      (end == text.length || RegExp(r'[\s.,!?;:()\[\]{}]').hasMatch(text[end]));
  static List<MessageMention> fromData(dynamic data) => data is List
      ? [
          for (final entry in data)
            if (entry is Map &&
                entry['userId'] is String &&
                entry['start'] is int &&
                entry['end'] is int)
              MessageMention(
                userId: entry['userId'],
                start: entry['start'],
                end: entry['end'],
              ),
        ]
      : [];
  static List<MessageMention> trimmed(
    String text,
    List<MessageMention> mentions,
  ) {
    final leading = text.length - text.trimLeft().length;
    final trimmed = text.trim();
    final sorted = List<MessageMention>.of(mentions)
      ..sort((a, b) => a.start.compareTo(b.start));
    return [
      for (final m in sorted)
        if (m.validFor(text) &&
            m.start >= leading &&
            m.end <= leading + trimmed.length)
          MessageMention(
            userId: m.userId,
            start: m.start - leading,
            end: m.end - leading,
          ),
    ];
  }
}

class MentionQuery {
  const MentionQuery(this.start, this.end, this.query);
  final int start;
  final int end;
  final String query;
}

// Editing a selected name removes its link; unrelated edits move its offsets.
class MentionDraft {
  String text = '';
  final mentions = <MessageMention>[];
  void update(String next) {
    if (text == next) return;
    var start = 0;
    while (start < text.length &&
        start < next.length &&
        text[start] == next[start]) {
      start++;
    }
    var oldEnd = text.length, newEnd = next.length;
    while (oldEnd > start &&
        newEnd > start &&
        text[oldEnd - 1] == next[newEnd - 1]) {
      oldEnd--;
      newEnd--;
    }
    final delta = newEnd - oldEnd;
    final kept = <MessageMention>[];
    for (final m in mentions) {
      if (oldEnd <= m.start) {
        kept.add(
          MessageMention(
            userId: m.userId,
            start: m.start + delta,
            end: m.end + delta,
          ),
        );
      } else if (start >= m.end) {
        kept.add(m);
      }
    }
    text = next;
    mentions
      ..clear()
      ..addAll(kept.where((m) => m.validFor(next)));
  }

  MentionQuery? queryAt(int caret) {
    if (caret < 0 || caret > text.length) return null;
    final start = text.lastIndexOf('@', caret == 0 ? 0 : caret - 1);
    if (start < 0 ||
        start >= caret ||
        (start > 0 && !RegExp(r'\s').hasMatch(text[start - 1]))) {
      return null;
    }
    if (mentions.any((m) => m.start == start)) return null;
    final query = text.substring(start + 1, caret);
    if (query.length > 50 || query.contains(RegExp(r'[\r\n@]'))) return null;
    return MentionQuery(start, caret, query);
  }

  int select(MentionQuery query, String userId, String name) {
    final label = '@${name.replaceAll(RegExp(r'[\r\n]+'), ' ')}';
    final next = text.replaceRange(query.start, query.end, '$label ');
    update(next);
    mentions.add(
      MessageMention(
        userId: userId,
        start: query.start,
        end: query.start + label.length,
      ),
    );
    return query.start + label.length + 1;
  }
}
