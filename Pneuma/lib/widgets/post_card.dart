// Shared goal/prayer presentation. Styling can change without changing the model.
import 'package:flutter/material.dart';

import '../models/app_store.dart';
import 'profile_avatar.dart';
import 'report_post_button.dart';
import 'hashtag_links.dart';

class PersonButton extends StatelessWidget {
  const PersonButton({super.key, required this.person, required this.onTap});
  final Person person;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    icon: ProfileAvatar(person: person, radius: 16),
    label: Text(
      person.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

class GoalProgress extends StatelessWidget {
  const GoalProgress({super.key, required this.post, required this.now});
  final Post post;
  final DateTime now;
  // Only two percentages: goal completion on top, follow-through underneath.
  @override
  Widget build(BuildContext context) {
    final dots = post.dots;
    final completion = post.completion.toStringAsFixed(0);
    final faithfulness = post.faithfulness(now).toStringAsFixed(0);
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 5,
            runSpacing: 6,
            children: [
              for (var i = 0; i < 10; i++)
                Tooltip(
                  message:
                      'Section ${i + 1}: ${dots[i] ? 'fully completed' : 'not fully completed'}',
                  child: Container(
                    width: 15,
                    height: 15,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dots[i]
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Semantics(
          label:
              '$completion percent of the goal complete. '
              '$faithfulness percent follow-through.',
          child: Column(
            children: [
              Text(
                '$completion%',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Container(
                width: 45,
                height: 1,
                color: Theme.of(context).colorScheme.outline,
              ),
              Text('$faithfulness%'),
            ],
          ),
        ),
      ],
    );
  }
}

class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.store,
    required this.post,
    required this.onOpen,
    required this.onProfile,
    this.showLike = false,
  });
  final AppStore store;
  final Post post;
  final VoidCallback onOpen;
  final ValueChanged<String> onProfile;
  final bool showLike;
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool _expanded = false;
  // Goals have a short preview; prayers can expand long details in place.
  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final post = widget.post;
    if (!store.safety.ready || !store.visiblePost(post)) {
      return const SizedBox.shrink();
    }
    final goal = post.kind == PostKind.goal;
    final updates = store.visibleUpdates(post);
    final limit = goal ? 100 : 1000;
    final details = post.description;
    final long = details.characters.length > limit;
    final text = long && !_expanded
        ? '${details.characters.take(limit)}…'
        : details;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ReportPostButton(store: widget.store, post: post),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: PersonButton(
                      person: widget.store.person(post.authorId),
                      onTap: () => widget.onProfile(post.authorId),
                    ),
                  ),
                ),
              ],
            ),
            InkWell(
              onTap: widget.onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  post.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            if (!goal)
              Text(
                post.answered ? 'Answered' : 'Unanswered',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.primary),
              ),
            if (!goal) ...[
              const SizedBox(height: 4),
              Text(
                post.prayerEndsAt == null
                    ? 'Always'
                    : '${post.prayerDurationLabel} · ${post.prayerEnded(store.now) ? 'Ended' : 'Ends'} ${post.prayerEndsAt!.month}/${post.prayerEndsAt!.day}/${post.prayerEndsAt!.year}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(text.isEmpty ? 'No details added.' : text),
            ),
            if (long)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                  label: Text(_expanded ? 'Show less' : 'Read more'),
                ),
              ),

            if (!goal && updates.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Latest update',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(
                updates.last.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: widget.onOpen,
                  child: const Text('View updates'),
                ),
              ),
            ],
            if (post.tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: HashtagLinks(
                  tags: post.tags,
                  onSelected: widget.store.requestFeedTag,
                ),
              ),
            if (goal) ...[
              const SizedBox(height: 18),
              Text(
                '${post.frequency.label} · ${post.durationLabel}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              GoalProgress(post: post, now: widget.store.now),
              const SizedBox(height: 6),
              Text(
                '${post.successfulCheckIns} successful / ${post.elapsedCheckIns(widget.store.now)} due / ${post.plannedCheckIns} planned check-ins',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton.icon(
                  onPressed: widget.onOpen,
                  icon: const Icon(Icons.chat_bubble_outline, size: 20),
                  label: Text(
                    post.commentCount == null
                        ? 'Comments'
                        : 'Comments ${compactCount(post.commentCount!)}',
                  ),
                ),
                const Spacer(),
                if (widget.showLike && !goal)
                  IconButton(
                    tooltip: post.likes.contains(widget.store.currentUserId)
                        ? 'Unlike prayer'
                        : 'Like prayer',
                    onPressed: () => widget.store.toggleLike(post),
                    icon: Icon(
                      post.likes.contains(widget.store.currentUserId)
                          ? Icons.favorite
                          : Icons.favorite_border,
                    ),
                  ),
                // Full prayer cards always display the like count.
                if (!goal) ...[
                  if (!widget.showLike)
                    const Icon(Icons.favorite_border, size: 20),
                  const SizedBox(width: 4),
                  Text(compactCount(post.likes.length)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// Consistent empty states keep every destination navigable when its list is empty.
class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.action});
  final String message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.inbox_outlined, size: 40),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}
