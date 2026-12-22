import 'package:drift/drift.dart';

import '../../features/catalog/data/local/catalog_tables.dart';
import '../../features/favorites/data/local/favorites_table.dart';
import 'app_database.steps.dart';
import 'sync_metadata_table.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    PokemonTable,
    TypesTable,
    PokemonTypesTable,
    FavoritesTable,
    SyncMetadataTable,
  ],
)
final class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: stepByStep(
      // KAN-28: datos para filtrar por generación y ordenar por estadísticas.
      from1To2: (m, schema) async {
        await m.addColumn(schema.pokemon, schema.pokemon.generation);
        await m.addColumn(schema.pokemon, schema.pokemon.baseStatTotal);
        await m.createIndex(schema.idxPokemonGeneration);
        await m.createIndex(schema.idxPokemonStatTotal);
      },
    ),
    beforeOpen: (details) async {
      // SQLite desactiva las claves foráneas en cada conexión nueva.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
