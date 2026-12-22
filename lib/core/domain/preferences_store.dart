/// Preferencias del usuario guardadas en el dispositivo, por clave.
///
/// Son datos propios: la sincronización del catálogo no las conoce (PS-11).
abstract interface class PreferencesStore {
  Future<String?> read(String key);

  /// Con null elimina la preferencia.
  Future<void> write(String key, String? value);
}
