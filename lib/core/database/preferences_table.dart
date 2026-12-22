import 'package:drift/drift.dart';

/// Preferencias del usuario. Sin relación con las tablas del catálogo.
@DataClassName('PreferenceRow')
class PreferencesTable extends Table {
  @override
  String get tableName => 'preferences';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
