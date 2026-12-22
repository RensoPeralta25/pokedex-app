import 'package:flutter/material.dart';

import '../domain/theme_preference.dart';
import 'theme_controller.dart';

class ThemeMenuButton extends StatelessWidget {
  const ThemeMenuButton({super.key, required this.controller});

  final ThemeController controller;

  static const _options = {
    ThemePreference.system: ('Tema del sistema', Icons.brightness_auto),
    ThemePreference.light: ('Tema claro', Icons.light_mode),
    ThemePreference.dark: ('Tema oscuro', Icons.dark_mode),
  };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, selected, _) => PopupMenuButton<ThemePreference>(
      tooltip: 'Cambiar tema',
      icon: Icon(_options[selected]!.$2),
      onSelected: controller.select,
      itemBuilder: (_) => [
        for (final MapEntry(key: preference, value: (label, _))
            in _options.entries)
          CheckedPopupMenuItem(
            value: preference,
            checked: preference == selected,
            child: Text(label),
          ),
      ],
    ),
  );
}
