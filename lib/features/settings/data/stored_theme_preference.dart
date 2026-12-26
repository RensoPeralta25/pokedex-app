import '../../../core/domain/preferences_store.dart';
import '../domain/theme_preference.dart';

final class StoredThemePreference implements ThemePreferenceRepository {
  StoredThemePreference(this._store);

  static const key = 'theme';

  final PreferencesStore _store;

  @override
  Future<ThemePreference> load() async {
    try {
      final saved = await _store.read(key);
      return ThemePreference.values.asNameMap()[saved] ??
          ThemePreference.system;
    } on Object {
      return ThemePreference.system;
    }
  }

  @override
  Future<void> save(ThemePreference preference) => _store.write(
    key,
    preference == ThemePreference.system ? null : preference.name,
  );
}
