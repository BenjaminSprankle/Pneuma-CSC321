import 'package:flutter/material.dart';
import '../models/app_store.dart';
import 'profile_avatar.dart';

class ProfilePicturePicker extends StatelessWidget {
  const ProfilePicturePicker({
    super.key,
    required this.character,
    required this.color,
    required this.onChanged,
  });

  final String character;
  final int color;
  final void Function(String character, int color) onChanged;

  static const _colors = <(String, int)>[
    ('Green', defaultAvatarColor),
    ('Blue', 0xff285a9f),
    ('Purple', 0xff7951a8),
    ('Rose', 0xffae395d),
    ('Orange', 0xffd57824),
    ('Gray', 0xff64748b),
    ('Black', 0xff000000),
    ('White', 0xffffffff),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Profile picture'),
      const SizedBox(height: 8),
      const Text('Choose 1–9 or A–Z and your own background color.'),
      const SizedBox(height: 16),
      Row(
        children: [
          CharacterAvatar(character: character, color: color, radius: 36),
          const SizedBox(width: 20),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: character,
              decoration: const InputDecoration(labelText: 'Letter or number'),
              items: [
                for (final value in profileCharacters.split(''))
                  DropdownMenuItem(value: value, child: Text(value)),
              ],
              onChanged: (value) {
                if (value != null) onChanged(value, color);
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final preset in _colors)
            IconButton(
              tooltip: '${preset.$1} background',
              onPressed: () => onChanged(character, preset.$2),
              style: IconButton.styleFrom(
                backgroundColor: Color(preset.$2),
                foregroundColor: Color(preset.$2).computeLuminance() > 0.179
                    ? Colors.black
                    : Colors.white,
                side: BorderSide(color: Theme.of(context).colorScheme.outline),
              ),
              icon: Icon(color == preset.$2 ? Icons.check : null),
            ),
        ],
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Custom color'),
        subtitle: Text(
          '#${(color & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}',
        ),
        children: [
          for (final channel in [('Red', 16), ('Green', 8), ('Blue', 0)])
            Row(
              children: [
                SizedBox(width: 52, child: Text(channel.$1)),
                Expanded(
                  child: Slider(
                    value: ((color >> channel.$2) & 255).toDouble(),
                    max: 255,
                    divisions: 255,
                    label: '${(color >> channel.$2) & 255}',
                    semanticFormatterCallback: (value) =>
                        '${channel.$1} ${value.round()}',
                    onChanged: (value) => onChanged(
                      character,
                      (color & ~(255 << channel.$2)) |
                          (value.round() << channel.$2),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    ],
  );
}
