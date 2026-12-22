/// Tema elegido por el usuario (RF-COM-06). Por defecto sigue al sistema.
enum ThemePreference { system, light, dark }

abstract interface class ThemePreferenceRepository {
  /// El tema guardado, o [ThemePreference.system] si no hay o no se puede leer.
  Future<ThemePreference> load();

  Future<void> save(ThemePreference preference);
}
