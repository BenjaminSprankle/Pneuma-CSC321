class HashtagSuggestion {
  const HashtagSuggestion(this.tag, this.publicPosts);
  final String tag;
  // Unknown is distinct from zero when a server count cannot be loaded.
  final int? publicPosts;
  String get countLabel => publicPosts == null
      ? 'Count unavailable'
      : '$publicPosts public ${publicPosts == 1 ? 'post' : 'posts'}';
}

String normalizeHashtag(String tag) =>
    tag.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase();

bool catalogueHashtag(String tag) =>
    tag.isNotEmpty &&
    tag.length <= 64 &&
    tag != '.' &&
    tag != '..' &&
    !RegExp(r'[\s/#,]').hasMatch(tag);

List<String> parseHashtags(String text) => text
    .split(RegExp(r'[\s,]+'))
    .map(normalizeHashtag)
    .where((tag) => tag.isNotEmpty)
    .toSet()
    .toList();

class FeedSearch {
  FeedSearch(String text) {
    for (final token in text.trim().toLowerCase().split(RegExp(r'[\s,]+'))) {
      if (token.startsWith('#')) {
        final tag = normalizeHashtag(token);
        if (tag.isNotEmpty) tags.add(tag);
      } else if (token.isNotEmpty) {
        words.add(token);
      }
    }
  }
  final Set<String> tags = {};
  final List<String> words = [];
  String? get queryTag => tags.firstOrNull;
  bool matches({required Iterable<String> postTags, required String text}) {
    final normalized = postTags.map(normalizeHashtag).toSet();
    final haystack = '$text ${normalized.join(' ')}'.toLowerCase();
    return tags.every(normalized.contains) && words.every(haystack.contains);
  }
}

// Autocomplete replaces only the token at the cursor, retaining other tags.
class HashtagToken {
  const HashtagToken(this.start, this.end, this.prefix);
  final int start;
  final int end;
  final String prefix;
  static HashtagToken? at(String text, int caret) {
    if (caret < 0 || caret > text.length) return null;
    var start = caret;
    var end = caret;
    final separator = RegExp(r'[\s,]');
    while (start > 0 && !separator.hasMatch(text[start - 1])) {
      start--;
    }
    while (end < text.length && !separator.hasMatch(text[end])) {
      end++;
    }
    final prefix = normalizeHashtag(text.substring(start, caret));
    if (prefix.length > 64 || (start == caret && text.isNotEmpty)) return null;
    return HashtagToken(start, end, prefix);
  }

  (String, int) select(String text, String tag) {
    final replacement = '#$tag ';
    return (
      text.replaceRange(start, end, replacement),
      start + replacement.length,
    );
  }
}
