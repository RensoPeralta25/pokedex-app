import 'package:flutter/material.dart';

import '../features/settings/domain/theme_preference.dart';

/// Los dos temas salen del mismo color, así que comparten identidad; Material
/// calcula los tonos con contraste suficiente para cada brillo.
ThemeData pokedexTheme(Brightness brightness) => ThemeData(
  colorSchemeSeed: Colors.red,
  brightness: brightness,
  useMaterial3: true,
);

ThemeMode themeModeOf(ThemePreference preference) => switch (preference) {
  ThemePreference.system => ThemeMode.system,
  ThemePreference.light => ThemeMode.light,
  ThemePreference.dark => ThemeMode.dark,
};
