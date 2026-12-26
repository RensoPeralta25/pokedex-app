import 'package:dart_final_project/core/database/app_database.dart';
import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/core/domain/sync_failure.dart';
import 'package:dart_final_project/features/catalog/data/local/drift_catalog_local_store.dart';
import 'package:dart_final_project/features/catalog/data/observable_catalog_repository.dart';
import 'package:dart_final_project/features/catalog/data/remote/poke_api_catalog_source.dart';
import 'package:dart_final_project/features/favorites/data/local/drift_favorites_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// PA-16 y PA-13 contra SQLite real y un PokéAPI de 150 Pokémon.
void main() {
  const total = 150;
  late AppDatabase db;
  late DriftCatalogLocalStore local;
  late ObservableCatalogRepository repository;
  late DateTime now;
  late List<Map<String, Object>> requests;
  late List<String> logs;
  int? failAtOffset;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    local = DriftCatalogLocalStore(db);
    now = DateTime.utc(2026, 12, 22, 9);
    requests = [];
    logs = [];
    failAtOffset = null;
    repository = ObservableCatalogRepository(
      local: local,
      remote: PokeApiCatalogSource(
        request: (_, variables) async {
          requests.add(variables);
          if (variables['id'] case final int id) {
            return _response([_row(id)]);
          }
          final offset = variables['offset']! as int;
          if (offset == failAtOffset) throw const FormatException('corte');
          final limit = variables['limit']! as int;
          return _response([
            for (var id = offset + 1; id <= total && id <= offset + limit; id++)
              _row(id),
          ]);
        },
      ),
      now: () => now,
      log: logs.add,
    );
  });

  Future<void> alter(String sql) async {
    await db.customUpdate(
      sql,
      updates: {db.pokemonTable, db.pokemonTypesTable, db.typesTable},
    );
  }

  Future<Map<String, int>> counts() async => {
    for (final table in ['pokemon', 'types', 'pokemon_types', 'favorites'])
      table:
          (await db
                  .customSelect('SELECT COUNT(*) AS c FROM $table')
                  .getSingle())
              .read<int>('c'),
  };

  test('restaura nombre y tipo alterados al abrir el detalle', () async {
    await repository.refresh();
    final names = <String?>[];
    final subscription = repository
        .watchPokemon(PokemonId(4))
        .listen((pokemon) => names.add(pokemon?.name));
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    await alter("INSERT INTO types (name) VALUES ('ghost')");
    await alter("UPDATE pokemon SET name = 'HACKEADO' WHERE id = 4");
    await alter(
      "UPDATE pokemon_types SET type_name = 'ghost' WHERE pokemon_id = 4",
    );
    await pumpEventQueue();
    expect(names.last, 'HACKEADO');

    await repository.refreshPokemon(PokemonId(4));
    await pumpEventQueue();
    expect(names.last, 'pokemon-4');
    final restored = await repository.watchPokemon(PokemonId(4)).first;
    expect(restored!.types, ['fire']);
    expect(logs.single, contains('nombre: HACKEADO → pokemon-4'));
    expect(logs.single, contains('tipos: ghost → fire'));
  });

  test(
    'la comprobación completa cubre todas las páginas descargadas',
    () async {
      await repository.refresh();
      for (var i = 0; i < 5; i++) {
        await repository.loadNextPage();
      }
      expect(await local.readNextOffset(), 120);

      await alter("UPDATE pokemon SET name = 'x' WHERE id IN (3, 118)");
      await alter('DELETE FROM pokemon WHERE id = 50');
      requests.clear();
      now = now.add(const Duration(hours: 1));
      await repository.refresh();

      expect(
        [for (final r in requests) (r['offset'], r['limit'])],
        [(0, 101), (100, 21)],
      );
      final snapshot = await repository.watchCatalog().first;
      expect(snapshot.items, hasLength(120));
      expect(snapshot.items.map((p) => p.name).toSet().contains('x'), isFalse);
      expect(snapshot.items[49].name, 'pokemon-50');
      expect(snapshot.items[49].types, ['fire']);
      expect(snapshot.lastUpdated, now);
      // «Cargar más» continúa donde iba: actualizar no reinicia la paginación.
      expect(await local.readNextOffset(), 120);
      expect(logs, hasLength(2));
    },
  );

  test('descargar todo continúa donde se interrumpió', () async {
    await repository.refresh();
    failAtOffset = 120;
    await expectLater(repository.loadRemaining(), throwsA(isA<SyncFailure>()));
    expect(await local.readNextOffset(), 120);
    expect((await counts())['pokemon'], 120);

    failAtOffset = null;
    await repository.loadRemaining();
    final snapshot = await repository.watchCatalog().first;
    expect(snapshot.items, hasLength(total));
    expect(snapshot.hasMore, isFalse);
  });

  test('completar columnas nuevas no se registra como corrección', () async {
    await repository.refresh();
    await alter('UPDATE pokemon SET generation = NULL, base_stat_total = NULL');
    await repository.refresh();
    expect(logs, isEmpty);
    final pokemon = await repository.watchPokemon(PokemonId(1)).first;
    expect(pokemon!.generation, 1);
    expect(pokemon.baseStatTotal, 95);
  });

  test('restaurar no toca favoritos', () async {
    await repository.refresh();
    final favorites = DriftFavoritesRepository(db);
    await favorites.setFavorite(PokemonId(4), isFavorite: true);
    await alter("UPDATE pokemon SET name = 'x' WHERE id = 4");

    await repository.refresh();
    await repository.refreshPokemon(PokemonId(4));
    expect(await favorites.watchFavoriteIds().first, {PokemonId(4)});
  });

  test('tres sincronizaciones seguidas conservan conteos (PA-13)', () async {
    await repository.refresh();
    final before = await counts();
    for (var i = 0; i < 3; i++) {
      await repository.refresh();
    }
    expect(await counts(), before);
    expect(logs, isEmpty);
  });

  test('sin diferencias no reescribe los registros', () async {
    await repository.refresh();
    final before = await db.select(db.pokemonTable).get();
    now = now.add(const Duration(hours: 1));
    await repository.refresh();
    expect(await db.select(db.pokemonTable).get(), before);
  });

  test('una comprobación interrumpida no avanza la fecha', () async {
    await repository.refresh();
    for (var i = 0; i < 5; i++) {
      await repository.loadNextPage();
    }
    final saved = await repository.watchCatalog().first;

    failAtOffset = 100;
    now = now.add(const Duration(hours: 1));
    await expectLater(repository.refresh(), throwsA(isA<SyncFailure>()));
    final after = await repository.watchCatalog().first;
    expect(after.items, hasLength(saved.items.length));
    expect(after.lastUpdated, saved.lastUpdated);
    expect(await local.readNextOffset(), 120);

    failAtOffset = null;
    await repository.refresh();
    expect((await repository.watchCatalog().first).lastUpdated, now);
  });
}

Map<String, dynamic> _response(List<Map<String, Object>> rows) => {
  'data': {'pokemon': rows},
};

Map<String, Object> _row(int id) => {
  'id': id,
  'nationalNumber': id,
  'name': 'pokemon-$id',
  'species': {'generation_id': 1},
  'stats': [
    {'base_stat': 45},
    {'base_stat': 50},
  ],
  'types': [
    {
      'type': {'name': 'fire'},
    },
  ],
  'sprites': [
    {'sprite': 'https://img.test/$id.png', 'artwork': null},
  ],
};
