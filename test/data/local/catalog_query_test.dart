import 'package:dart_final_project/core/database/app_database.dart';
import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/features/catalog/data/local/drift_catalog_local_store.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_query.dart';
import 'package:dart_final_project/features/catalog/domain/pokemon_summary.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftCatalogLocalStore store;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    store = DriftCatalogLocalStore(db);
    await store.upsertPage(
      items: [
        _pokemon(1, 'bulbasaur', ['grass', 'poison'], 1, 318),
        _pokemon(6, 'charizard', ['fire', 'flying'], 1, 534),
        _pokemon(25, 'pikachu', ['electric'], 1, 320),
        _pokemon(43, 'oddish', ['grass', 'poison'], 1, 320),
        _pokemon(122, 'mr-mime', ['psychic', 'fairy'], 1, 460),
        _pokemon(152, 'chikorita', ['grass'], 2, 318),
        _pokemon(172, 'pichu', ['electric'], 2, 205),
        _pokemon(9999, 'sin-datos', ['normal'], null, null),
      ],
      nextOffset: 20,
      updatedAt: DateTime.utc(2026, 12, 22),
    );
  });

  Future<List<String>> names(CatalogQuery query) async => [
    for (final pokemon in (await store.watchCatalog(query).first).items)
      pokemon.name,
  ];

  test('busca por parte del nombre, sin distinguir mayúsculas', () async {
    expect(await names(const CatalogQuery(search: ' CHU ')), [
      'pikachu',
      'pichu',
    ]);
    expect(await names(const CatalogQuery(search: 'mr mime')), ['mr-mime']);
    // Los comodines de LIKE se tratan como texto.
    expect(await names(const CatalogQuery(search: '%')), isEmpty);
    expect(await names(const CatalogQuery(search: '_')), isEmpty);
    expect(await names(const CatalogQuery(search: r'\')), isEmpty);
    expect(await names(const CatalogQuery(search: "' OR 1=1 --")), isEmpty);
  });

  test('filtra por generación y exige todos los tipos elegidos', () async {
    expect(await names(const CatalogQuery(generation: 2)), [
      'chikorita',
      'pichu',
    ]);
    expect(await names(const CatalogQuery(types: {'grass'})), [
      'bulbasaur',
      'oddish',
      'chikorita',
    ]);
    expect(await names(const CatalogQuery(types: {'grass', 'poison'})), [
      'bulbasaur',
      'oddish',
    ]);
  });

  test('ordena por nombre, número y total, con los vacíos al final', () async {
    expect((await names(const CatalogQuery(sort: CatalogSort.name))).take(3), [
      'bulbasaur',
      'charizard',
      'chikorita',
    ]);
    expect(
      (await names(const CatalogQuery(descending: true))).first,
      'sin-datos',
    );
    final strongest = await names(
      const CatalogQuery(sort: CatalogSort.statTotal, descending: true),
    );
    expect(strongest.take(4), ['charizard', 'mr-mime', 'pikachu', 'oddish']);
    expect(strongest.last, 'sin-datos');
    final weakest = await names(
      const CatalogQuery(sort: CatalogSort.statTotal),
    );
    expect(weakest.first, 'pichu');
    expect(weakest.last, 'sin-datos');
  });

  test('combina búsqueda, filtros y orden, e informa el total local', () async {
    final snapshot = await store
        .watchCatalog(
          const CatalogQuery(
            search: 'i',
            types: {'grass'},
            sort: CatalogSort.name,
            descending: true,
          ),
        )
        .first;
    expect(snapshot.items.map((p) => p.name), ['oddish', 'chikorita']);
    expect(snapshot.items.first.types, ['grass', 'poison']);
    expect(snapshot.localCount, 8);
    expect(snapshot.hasMore, isTrue);
  });

  test('una descarga nueva actualiza la búsqueda abierta', () async {
    final results = <List<String>>[];
    final subscription = store
        .watchCatalog(const CatalogQuery(search: 'raichu'))
        .listen((s) => results.add([for (final p in s.items) p.name]));
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    await store.upsertPage(
      items: [
        _pokemon(26, 'raichu', ['electric'], 1, 485),
      ],
      nextOffset: null,
      updatedAt: DateTime.utc(2026, 12, 22),
    );
    await pumpEventQueue();
    expect(results.first, isEmpty);
    expect(results.last, ['raichu']);
  });

  test('los filtros y órdenes usan los índices documentados', () async {
    Future<String> plan(String sql) async => [
      for (final row in await db.customSelect('EXPLAIN QUERY PLAN $sql').get())
        row.read<String>('detail'),
    ].join(' | ');

    expect(
      await plan('SELECT * FROM pokemon WHERE generation = 1'),
      contains('idx_pokemon_generation'),
    );
    expect(
      await plan(
        "SELECT pokemon_id FROM pokemon_types WHERE type_name = 'fire'",
      ),
      contains('idx_pokemon_types_type'),
    );
    expect(
      await plan('SELECT * FROM pokemon ORDER BY name, id'),
      contains('idx_pokemon_name'),
    );
    expect(
      await plan(
        'SELECT * FROM pokemon ORDER BY base_stat_total DESC NULLS LAST',
      ),
      contains('idx_pokemon_stat_total'),
    );
  });
}

PokemonSummary _pokemon(
  int id,
  String name,
  List<String> types,
  int? generation,
  int? total,
) => PokemonSummary(
  id: PokemonId(id),
  name: name,
  nationalNumber: id,
  types: types,
  generation: generation,
  baseStatTotal: total,
);
