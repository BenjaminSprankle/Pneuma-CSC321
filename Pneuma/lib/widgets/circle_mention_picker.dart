import 'package:flutter/material.dart';

import '../models/app_store.dart';
import 'profile_avatar.dart';

class CircleMentionPicker extends StatelessWidget {
  const CircleMentionPicker({
    super.key,
    required this.store,
    required this.circle,
    required this.query,
    required this.onSelect,
  });
  final AppStore store;
  final Circle circle;
  final String query;
  final ValueChanged<Person> onSelect;
  @override
  Widget build(BuildContext context) {
    final available = store.mentionableMembers(circle).toList();
    for (final id in available) {
      store.person(id);
    }
    final people =
        available
            .where(store.people.containsKey)
            .map((id) => store.people[id]!)
            .toList()
          ..sort((a, b) {
            final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
            return name == 0 ? a.id.compareTo(b.id) : name;
          });
    final matches = people
        .where((p) => p.name.toLowerCase().contains(query.trim().toLowerCase()))
        .toList();
    String? duplicateLabel(Person person) {
      final duplicates = people
          .where((p) => p.name.toLowerCase() == person.name.toLowerCase())
          .toList();
      if (duplicates.length < 2) return null;
      var length = person.id.length < 6 ? person.id.length : 6;
      while (length < person.id.length &&
          duplicates.any(
            (p) =>
                p.id != person.id &&
                p.id.endsWith(person.id.substring(person.id.length - length)),
          )) {
        length++;
      }
      return 'Member ${person.id.substring(person.id.length - length)}';
    }

    return TextFieldTapRegion(
      child: Material(
        key: const ValueKey('mention-picker'),
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: matches.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  people.length < available.length
                      ? 'Loading Circle members...'
                      : 'No matching Circle members.',
                ),
              )
            : ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final person = matches[index];
                  final duplicate = duplicateLabel(person);
                  return ListTile(
                    key: ValueKey('mention-person-${person.id}'),
                    dense: true,
                    leading: ProfileAvatar(person: person, radius: 14),
                    title: Text(person.name),
                    subtitle: Text(
                      duplicate == null
                          ? 'Select to notify ${person.name}'
                          : 'Select to notify - $duplicate',
                    ),
                    onTap: () => onSelect(person),
                  );
                },
              ),
      ),
    );
  }
}
