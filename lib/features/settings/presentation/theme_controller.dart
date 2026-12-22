import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/theme_preference.dart';

/// Tema activo. La aplicación se redibuja al cambiar.
final class ThemeController extends ValueNotifier<ThemePreference> {
  ThemeController(this._repository) : super(ThemePreference.system);

  final ThemePreferenceRepository _repository;
  bool _chosen = false;

  /// No retrasa el arranque: se abre con el tema del sistema y se aplica el
  /// guardado en cuanto se lee.
  Future<void> restore() async {
    final saved = await _repository.load();
    // Si el usuario ya eligió otro mientras se leía, manda su elección.
    if (!_chosen) value = saved;
  }

  void select(ThemePreference preference) {
    _chosen = true;
    value = preference;
    // Si no se puede guardar, el tema sigue activo en esta sesión.
    unawaited(_repository.save(preference).catchError((Object _) {}));
  }
}
