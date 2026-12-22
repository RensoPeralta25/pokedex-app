import '../domain/preferences_store.dart';

/// Doble en memoria para pruebas y para la versión de demostración.
final class MemoryPreferencesStore implements PreferencesStore {
  MemoryPreferencesStore([Map<String, String> initial = const {}])
    : values = {...initial};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}
