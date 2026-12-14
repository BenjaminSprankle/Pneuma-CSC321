import 'package:flutter/material.dart';

class NotificationDot extends StatelessWidget {
  const NotificationDot({
    super.key,
    required this.visible,
    this.mention = false,
  });
  final bool visible;
  final bool mention;
  @override
  Widget build(BuildContext context) => visible
      ? Semantics(
          label: mention ? 'You were mentioned' : 'New activity',
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: mention
                  ? const Color(0xFFFFC107)
                  : const Color(0xFFD74343),
              shape: BoxShape.circle,
            ),
          ),
        )
      : const SizedBox(width: 7, height: 7);
}

class ActivityLabel extends StatelessWidget {
  const ActivityLabel({
    super.key,
    required this.label,
    required this.visible,
    this.mention = false,
  });
  final String label;
  final bool visible;
  final bool mention;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      const SizedBox(width: 8),
      NotificationDot(visible: visible, mention: mention),
    ],
  );
}
