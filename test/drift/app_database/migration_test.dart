import 'package:dart_final_project/core/database/app_database.dart';
import 'package:dart_final_project/features/catalog/data/local/drift_catalog_local_store.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  final latest = GeneratedHelper.versions.last;
  for (final version in GeneratedHelper.versions) {
    test('migra de v$version al esquema actual (v$latest)', () async {
      final connection = await verifier.startAt(version);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(db, latest);
    });
  }

  test('migrar desde v1 conserva catálogo, favoritos y metadatos', () async {
    final schema = await verifier.schemaAt(1);
    schema.rawDatabase
      ..execute(
        "INSERT INTO pokemon (id, name, national_number, updated_at) "
        "VALUES (25, 'pikachu', 25, '2026-11-16T10:00:00.000Z')",
      )
      ..execute("INSERT INTO types (name) VALUES ('electric')")
      ..execute(
        "INSERT INTO pokemon_types (pokemon_id, slot, type_name) "
        "VALUES (25, 1, 'electric')",
      )
      ..execute(
        "INSERT INTO favorites (pokemon_id, created_at) "
        "VALUES (25, '2026-11-16T10:00:00.000Z')",
      )
      ..execute(
        "INSERT INTO sync_metadata "
        "(resource_key, last_success_at, next_offset, status) "
        "VALUES ('catalog', '2026-11-16T10:00:00.000Z', 20, 'success')",
      );
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);

    final snapshot = await DriftCatalogLocalStore(db).watchCatalog().first;
    expect(snapshot.items.single.name, 'pikachu');
    expect(snapshot.items.single.types, ['electric']);
    expect(snapshot.items.single.generation, isNull);
    expect(snapshot.hasMore, isTrue);
    expect(await db.select(db.favoritesTable).get(), hasLength(1));
  });

  test('una base nueva coincide con la definición actual de tablas', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await db.validateDatabaseSchema();
  });
}
