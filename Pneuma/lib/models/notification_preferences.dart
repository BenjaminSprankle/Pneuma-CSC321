enum NotificationOption {
  inbox('Show activity in Inbox'),
  badges('Show notification dots'),
  prayerComments('Comments on my prayers'),
  prayerLikes('Likes on my prayers'),
  prayerUpdates('Updates to prayers I follow'),
  answeredPrayers('Answered status changes on followed prayers'),
  goalComments('Comments on my goals'),
  goalCheckIns('Goal check-ins available today'),
  circleMessages('New chat messages'),
  circleReplies('Replies to my messages'),
  circleMentions('Mentions of me (yellow dot)'),
  circlePins('New or replaced pinned messages'),
  circleGoals('Goals and progress'),
  circlePrayers('Prayers and updates'),
  circleComments('Comments on Circle posts'),
  friendRequests('Incoming friend requests'),
  circleInvites('Circle invitations');

  const NotificationOption(this.label);
  final String label;
}

// Missing options inherit the global preference; older accounts keep their alerts.
class NotificationRule {
  const NotificationRule({this.enabled = true, this.options = const {}});
  final bool enabled;
  final Map<NotificationOption, bool> options;

  factory NotificationRule.fromData(Map<String, dynamic> data) =>
      NotificationRule(
        enabled: data['enabled'] != false,
        options: {
          for (final option in NotificationOption.values)
            if (data[option.name] is bool) option: data[option.name] as bool,
        },
      );

  Map<String, dynamic> toData() => {
    'enabled': enabled,
    for (final entry in options.entries) entry.key.name: entry.value,
  };

  NotificationRule withEnabled(bool value) =>
      NotificationRule(enabled: value, options: options);

  NotificationRule withOption(NotificationOption option, bool? value) =>
      NotificationRule(
        enabled: enabled,
        options: {...options, option: ?value}
          ..removeWhere((key, _) => key == option && value == null),
      );
}

class NotificationPreferences {
  final rules = <String, NotificationRule>{};
  NotificationRule get global => rules['global'] ?? const NotificationRule();
  bool allows(NotificationOption option, {String? personId, String? circleId}) {
    if (!global.enabled) return false;
    final circle = rules['circle-$circleId'];
    final person = rules['person-$personId'];
    if (circle?.enabled == false || person?.enabled == false) return false;
    // Global switches are the ceiling; overrides can narrow what you receive.
    return (global.options[option] ?? true) &&
        (circle?.options[option] ?? true) &&
        (person?.options[option] ?? true);
  }
}
