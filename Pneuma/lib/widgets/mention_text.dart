import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/message_mentions.dart';

// Links use the selected account ID, even when names are duplicated or renamed.
class MentionText extends StatefulWidget {
  const MentionText({
    super.key,
    required this.text,
    required this.mentions,
    required this.onOpen,
    this.style,
  });
  final String text;
  final List<MessageMention> mentions;
  final ValueChanged<String> onOpen;
  final TextStyle? style;
  @override
  State<MentionText> createState() => _MentionTextState();
}

class _MentionTextState extends State<MentionText> {
  final _links = <String, TapGestureRecognizer>{};
  @override
  void dispose() {
    for (final link in _links.values) {
      link.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mentions =
        widget.mentions.where((m) => m.validFor(widget.text)).toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final ids = mentions.map((m) => m.userId).toSet();
    for (final id in _links.keys.where((id) => !ids.contains(id)).toList()) {
      _links.remove(id)!.dispose();
    }
    final spans = <InlineSpan>[];
    var position = 0;
    for (final m in mentions) {
      if (m.start < position) continue;
      if (m.start > position) {
        spans.add(TextSpan(text: widget.text.substring(position, m.start)));
      }
      final link = _links.putIfAbsent(
        m.userId,
        () => TapGestureRecognizer()..onTap = () => widget.onOpen(m.userId),
      );
      spans.add(
        TextSpan(
          text: widget.text.substring(m.start, m.end),
          recognizer: link,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
          ),
        ),
      );
      position = m.end;
    }
    spans.add(TextSpan(text: widget.text.substring(position)));
    return Text.rich(TextSpan(children: spans), style: widget.style);
  }
}
