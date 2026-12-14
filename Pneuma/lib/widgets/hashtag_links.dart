import 'package:flutter/material.dart';

class HashtagLinks extends StatelessWidget {
  const HashtagLinks({super.key, required this.tags, required this.onSelected});
  final Iterable<String> tags;
  final ValueChanged<String> onSelected;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 2,
    children: [
      for (final tag in tags)
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => onSelected(tag),
          child: Text(
            '#$tag',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary),
          ),
        ),
    ],
  );
}
