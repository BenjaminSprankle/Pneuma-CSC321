import 'package:flutter/material.dart';

import '../models/app_store.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.person,
    this.radius = 20,
    this.transparent = false,
  });

  final Person person;
  final double radius;
  final bool transparent;

  @override
  Widget build(BuildContext context) => transparent
      ? SizedBox.square(
          dimension: radius * 2,
          child: Center(
            child: Text(
              person.avatarCharacter,
              style: TextStyle(
                fontSize: radius,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        )
      : CharacterAvatar(
          character: person.avatarCharacter,
          color: person.avatarColor,
          radius: radius,
        );
}

// One renderer keeps the editor preview, profile, chat and feed consistent.
class CharacterAvatar extends StatelessWidget {
  const CharacterAvatar({
    super.key,
    required this.character,
    required this.color,
    this.radius = 20,
  });

  final String character;
  final int color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final background = Color(color);
    // This threshold chooses the stronger black/white contrast for any RGB color.
    final foreground = background.computeLuminance() > 0.179
        ? Colors.black
        : Colors.white;
    return CircleAvatar(
      radius: radius,
      backgroundColor: background,
      foregroundColor: foreground,
      child: Text(
        character,
        style: TextStyle(
          fontSize: radius,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}
