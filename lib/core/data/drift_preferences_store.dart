import '../database/app_database.dart';
import '../domain/preferences_store.dart';

final class DriftPreferencesStore implements PreferencesStore {
  DriftPreferencesStore(this._db);

  final AppDatabase _db;

  @override
  Future<String?> read(String key) async {
    final row = await (_db.select(
      _db.preferencesTable,
    )..where((row) => row.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      await (_db.delete(
        _db.preferencesTable,
      )..where((row) => row.key.equals(key))).go();
      return;
    }
    await _db
        .into(_db.preferencesTable)
        .insertOnConflictUpdate(
          PreferencesTableCompanion.insert(key: key, value: value),
        );
  }
}
