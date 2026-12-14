import 'package:flutter/material.dart';

import '../widgets/screen_actions.dart';
import '../widgets/pneuma_icons.dart';

import '../models/app_store.dart';
import '../models/notification_preferences.dart';

const notificationGroups = <String, List<NotificationOption>>{
  'Prayers': [
    NotificationOption.prayerComments,
    NotificationOption.prayerLikes,
    NotificationOption.prayerUpdates,
    NotificationOption.answeredPrayers,
  ],
  'Goals': [NotificationOption.goalCheckIns, NotificationOption.goalComments],
  'Circles': [
    NotificationOption.circleMessages,
    NotificationOption.circleReplies,
    NotificationOption.circleMentions,
    NotificationOption.circlePins,
    NotificationOption.circlePrayers,
    NotificationOption.circleGoals,
    NotificationOption.circleComments,
  ],
  'Friends & requests': [
    NotificationOption.friendRequests,
    NotificationOption.circleInvites,
  ],
};

class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key, required this.store});
  final AppStore store;

  Future<void> _save(
    BuildContext context,
    String key,
    NotificationRule? rule,
  ) => saveAction(context, store, () => store.saveNotificationRule(key, rule));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final rule = store.notifications.global;
            Widget option(NotificationOption option) => SwitchListTile.adaptive(
              key: ValueKey('notification-${option.name}'),
              title: Text(option.label),
              value: rule.options[option] ?? true,
              onChanged: !rule.enabled || store.saving
                  ? null
                  : (value) => _save(
                      context,
                      'global',
                      rule.withOption(option, value),
                    ),
            );
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Choose what gets your attention while you use Pneuma. These settings are saved to your account. Phone push notifications are not available yet.',
                ),
                const SizedBox(height: 12),
                Card(
                  child: SwitchListTile.adaptive(
                    key: const ValueKey('notifications-enabled'),
                    title: const Text('In-app notifications'),
                    subtitle: const Text(
                      'Your content, conversations, and requests stay available when alerts are off.',
                    ),
                    value: rule.enabled,
                    onChanged: store.saving
                        ? null
                        : (value) =>
                              _save(context, 'global', rule.withEnabled(value)),
                  ),
                ),
                Card(
                  child: Column(
                    children: [
                      option(NotificationOption.inbox),
                      option(NotificationOption.badges),
                    ],
                  ),
                ),
                for (final group in notificationGroups.entries)
                  Card(
                    child: ExpansionTile(
                      key: PageStorageKey('notification-group-${group.key}'),
                      title: Text(group.key),
                      subtitle: Text(
                        '${group.value.where((o) => rule.options[o] ?? true).length} of ${group.value.length} enabled',
                      ),
                      children: group.value.map(option).toList(),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Make exceptions',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Text(
                  'Mute a Circle or person, or narrow their alerts. Your global switches apply everywhere.',
                ),
                for (final circles in [true, false])
                  ListTile(
                    leading: Icon(
                      circles ? PneumaIcons.circles : PneumaIcons.account,
                    ),
                    title: Text(circles ? 'By Circle' : 'By person'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => pushScreen(
                      context,
                      (_) => NotificationOverridesScreen(
                        store: store,
                        circles: circles,
                      ),
                    ),
                  ),
                if (store.homeActivity.follows.values.any((f) => f.ignored))
                  Card(
                    child: ExpansionTile(
                      title: const Text('Ignored prayer updates'),
                      children: [
                        for (final entry
                            in store.homeActivity.follows.entries.where(
                              (e) => e.value.ignored,
                            ))
                          ListTile(
                            title: Text(
                              store.posts
                                      .where((p) => p.id == entry.key)
                                      .firstOrNull
                                      ?.title ??
                                  'Prayer updates',
                            ),
                            trailing: TextButton(
                              onPressed: store.saving
                                  ? null
                                  : () => saveAction(
                                      context,
                                      store,
                                      () => store.ignorePrayerUpdates(
                                        entry.key,
                                        false,
                                      ),
                                    ),
                              child: const Text('Follow again'),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: store.saving
                      ? null
                      : () async {
                          if (!await confirmAction(
                            context,
                            'Reset notification settings?',
                            'Turn all in-app alerts back on and remove your Circle and person overrides.',
                            confirmLabel: 'Reset',
                          )) {
                            return;
                          }
                          if (!context.mounted) return;
                          await saveAction(context, store, () {
                            for (final key
                                in store.notifications.rules.keys.toList()) {
                              store.saveNotificationRule(key, null);
                            }
                          });
                        },
                  child: const Text('Reset notification settings'),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class NotificationOverridesScreen extends StatefulWidget {
  const NotificationOverridesScreen({
    super.key,
    required this.store,
    required this.circles,
  });
  final AppStore store;
  final bool circles;
  @override
  State<NotificationOverridesScreen> createState() =>
      _NotificationOverridesScreenState();
}

class _NotificationOverridesScreenState
    extends State<NotificationOverridesScreen> {
  String _search = '';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.circles ? 'Circle notifications' : 'People notifications',
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: AnimatedBuilder(
          animation: widget.store,
          builder: (context, _) {
            final store = widget.store;
            final choices = <String, String>{
              if (widget.circles)
                for (final circle in store.circles.where(
                  (c) => c.members.contains(store.currentUserId),
                ))
                  circle.id: circle.name,
              if (!widget.circles)
                for (final person in store.people.values.where(
                  (p) =>
                      p.id != store.currentUserId && !store.safety.hides(p.id),
                ))
                  person.id: person.name,
              // Retain saved overrides even if a person is outside loaded discovery results.
              for (final key in store.notifications.rules.keys.where(
                (k) => k.startsWith(widget.circles ? 'circle-' : 'person-'),
              ))
                key.substring(7): widget.circles
                    ? store.circles
                              .where((c) => c.id == key.substring(7))
                              .firstOrNull
                              ?.name ??
                          'Previous Circle'
                    : store.people[key.substring(7)]?.name ?? 'Member',
            };
            final entries =
                choices.entries
                    .where((e) => e.value.toLowerCase().contains(_search))
                    .toList()
                  ..sort(
                    (a, b) =>
                        a.value.toLowerCase().compareTo(b.value.toLowerCase()),
                  );
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.circles ? 'Choose a Circle to adjust its alerts.' : 'Choose from loaded community members. Muting alerts does not block a person or hide their content.',
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search by name',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                ),
                const SizedBox(height: 12),
                if (entries.isEmpty) const Text('No matches.'),
                for (final entry in entries)
                  ListTile(
                    title: Text(entry.value),
                    subtitle: Text(switch (store
                        .notifications
                        .rules['${widget.circles ? 'circle' : 'person'}-${entry.key}']) {
                      null => 'Uses default settings',
                      final rule when !rule.enabled => 'Muted',
                      _ => 'Custom settings',
                    }),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => pushScreen(
                      context,
                      (_) => NotificationOverrideScreen(
                        store: store,
                        targetId: entry.key,
                        name: entry.value,
                        circle: widget.circles,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class NotificationOverrideScreen extends StatelessWidget {
  const NotificationOverrideScreen({
    super.key,
    required this.store,
    required this.targetId,
    required this.name,
    required this.circle,
  });
  final AppStore store;
  final String targetId;
  final String name;
  final bool circle;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(name)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final key = '${circle ? 'circle' : 'person'}-$targetId';
            final rule =
                store.notifications.rules[key] ?? const NotificationRule();
            final options = circle
                ? [
                    ...notificationGroups['Circles']!,
                    NotificationOption.circleInvites,
                  ]
                : notificationGroups.values
                      .expand((v) => v)
                      .where((o) => o != NotificationOption.goalCheckIns)
                      .toList();
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SwitchListTile.adaptive(
                  title: Text(
                    circle
                        ? 'Notifications from this Circle'
                        : 'Notifications from this person',
                  ),
                  subtitle: const Text(
                    'Turn off to mute all alerts from this source.',
                  ),
                  value: rule.enabled,
                  onChanged: store.saving
                      ? null
                      : (value) => saveAction(
                          context,
                          store,
                          () => store.saveNotificationRule(
                            key,
                            rule.withEnabled(value),
                          ),
                        ),
                ),
                if (!store.notifications.global.enabled)
                  const Text(
                    'All in-app notifications are currently off in your global settings.',
                  ),
                for (final group in notificationGroups.entries)
                  if (group.value.any(options.contains))
                    Card(
                      child: ExpansionTile(
                        title: Text(group.key),
                        children: [
                          for (final option in group.value.where(
                            options.contains,
                          ))
                            SwitchListTile.adaptive(
                              title: Text(option.label),
                              subtitle:
                                  (store.notifications.global.options[option] ??
                                      true)
                                  ? null
                                  : const Text('Off in your global settings'),
                              value: rule.options[option] ?? true,
                              onChanged: !rule.enabled || store.saving
                                  ? null
                                  : (value) => saveAction(
                                      context,
                                      store,
                                      () => store.saveNotificationRule(
                                        key,
                                        rule.withOption(option, value),
                                      ),
                                    ),
                            ),
                        ],
                      ),
                    ),
                TextButton(
                  onPressed: store.saving
                      ? null
                      : () => saveAction(
                          context,
                          store,
                          () => store.saveNotificationRule(key, null),
                        ),
                  child: const Text('Use default settings'),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
