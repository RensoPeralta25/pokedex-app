import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/sync_metadata_table.dart';
import '../../../../core/domain/pokemon_id.dart';
import '../../../../core/domain/sync_failure.dart';
import '../../domain/catalog_query.dart';
import '../../domain/catalog_snapshot.dart';
import '../../domain/pokemon_summary.dart';
import 'catalog_correction.dart';
import 'catalog_local_store.dart';

final class DriftCatalogLocalStore implements CatalogLocalStore {
  DriftCatalogLocalStore(this._db);

  static const resourceKey = 'catalog';

  final AppDatabase _db;

  @override
  Stream<CatalogSnapshot> watchCatalog([
    CatalogQuery query = const CatalogQuery(),
  ]) {
    // Drift vuelve a emitir esta consulta al confirmarse cualquier escritura
    // sobre estas tablas; cada emisión repite la búsqueda.
    final changes = _db.customSelect(
      'SELECT 1',
      readsFrom: {
        _db.pokemonTable,
        _db.pokemonTypesTable,
        _db.syncMetadataTable,
      },
    );
    return changes.watch().asyncMap((_) => _readSnapshot(query));
  }

  @override
  Stream<PokemonSummary?> watchPokemon(PokemonId id) => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {_db.pokemonTable, _db.pokemonTypesTable},
      )
      .watch()
      .asyncMap((_) async => (await _readPokemon([id.value]))[id.value]);

  @override
  Future<bool> hasSynced() async =>
      (await _readMetadata())?.lastSuccessAt != null;

  @override
  Future<int?> readNextOffset() async => (await _readMetadata())?.nextOffset;

  @override
  Future<List<CatalogCorrection>> upsertPage({
    required List<PokemonSummary> items,
    required int? nextOffset,
    required DateTime updatedAt,
  }) => _reconcile(
    items,
    updatedAt.toUtc(),
    metadata: _successMetadata(nextOffset, updatedAt),
  );

  @override
  Future<List<CatalogCorrection>> reconcile({
    required List<PokemonSummary> items,
    required DateTime updatedAt,
  }) => _reconcile(items, updatedAt.toUtc());

  /// Compara y escribe en una transacción. Los registros y los metadatos van en
  /// un solo lote: Drift avisa a los observadores por cada escritura exitosa,
  /// aunque la transacción se revierta después.
  Future<List<CatalogCorrection>> _reconcile(
    List<PokemonSummary> items,
    DateTime utc, {
    SyncMetadataTableCompanion? metadata,
  }) => _db.transaction(() async {
    final local = await _readPokemon([for (final item in items) item.id.value]);
    final changed = <PokemonSummary>[];
    final corrections = <CatalogCorrection>[];
    for (final remote in items) {
      final saved = local[remote.id.value];
      if (saved == null) {
        changed.add(remote);
        continue;
      }
      final fields = _differences(saved, remote);
      if (fields.isEmpty) continue;
      changed.add(remote);
      // Completar columnas vacías de una versión anterior no es corregir.
      final altered = [
        for (final (:text, :wasEmpty) in fields)
          if (!wasEmpty) text,
      ];
      if (altered.isNotEmpty) {
        corrections.add(CatalogCorrection(remote.id, altered));
      }
    }
    if (changed.isNotEmpty || metadata != null) {
      await _write(changed, utc, metadata);
    }
    return corrections;
  });

  @override
  Future<void> completeSync({
    required int? nextOffset,
    required DateTime updatedAt,
  }) => _db
      .into(_db.syncMetadataTable)
      .insertOnConflictUpdate(_successMetadata(nextOffset, updatedAt));

  static SyncMetadataTableCompanion _successMetadata(
    int? nextOffset,
    DateTime updatedAt,
  ) => SyncMetadataTableCompanion.insert(
    resourceKey: resourceKey,
    lastSuccessAt: Value(updatedAt.toUtc()),
    nextOffset: Value(nextOffset),
    status: SyncStatus.success,
  );

  /// Comparación por campos (PS-12). PokéAPI es la autoridad: cualquier
  /// diferencia cuenta, sin importar quién la causó.
  static List<({String text, bool wasEmpty})> _differences(
    PokemonSummary local,
    PokemonSummary remote,
  ) {
    String types(PokemonSummary pokemon) => pokemon.types.join('/');
    return [
      for (final (field, before, after) in [
        ('nombre', local.name, remote.name),
        ('número', local.nationalNumber, remote.nationalNumber),
        ('tipos', types(local), types(remote)),
        ('arte', local.artworkUrl, remote.artworkUrl),
        ('sprite', local.spriteUrl, remote.spriteUrl),
        ('generación', local.generation, remote.generation),
        ('total', local.baseStatTotal, remote.baseStatTotal),
      ])
        if (before != after)
          (text: '$field: $before → $after', wasEmpty: before == null),
    ];
  }

  Future<void> _write(
    List<PokemonSummary> items,
    DateTime utc,
    SyncMetadataTableCompanion? metadata,
  ) {
    final ids = [for (final pokemon in items) pokemon.id.value];
    final typeNames = {for (final pokemon in items) ...pokemon.types};

    return _db.batch((batch) {
      batch.insertAll(_db.typesTable, [
        for (final name in typeNames) TypesTableCompanion.insert(name: name),
      ], mode: InsertMode.insertOrIgnore);

      // ON CONFLICT DO UPDATE, no INSERT OR REPLACE: REPLACE borra la fila
      // y dispararía la cascada sobre pokemon_types.
      batch.insertAllOnConflictUpdate(_db.pokemonTable, [
        for (final pokemon in items)
          PokemonTableCompanion.insert(
            id: Value(pokemon.id.value),
            name: pokemon.name,
            nationalNumber: Value(pokemon.nationalNumber),
            artworkUrl: Value(pokemon.artworkUrl?.toString()),
            spriteUrl: Value(pokemon.spriteUrl?.toString()),
            generation: Value(pokemon.generation),
            baseStatTotal: Value(pokemon.baseStatTotal),
            updatedAt: utc,
          ),
      ]);

      batch.deleteWhere(
        _db.pokemonTypesTable,
        (row) => row.pokemonId.isIn(ids),
      );
      batch.insertAll(_db.pokemonTypesTable, [
        for (final pokemon in items)
          for (final (index, type) in pokemon.types.indexed)
            PokemonTypesTableCompanion.insert(
              pokemonId: pokemon.id.value,
              slot: index + 1,
              typeName: type,
            ),
      ]);

      if (metadata != null) {
        batch.insertAllOnConflictUpdate(_db.syncMetadataTable, [metadata]);
      }
    });
  }

  @override
  Future<void> recordSyncFailure(SyncFailureKind kind) {
    // Solo se escriben la clave y el estado: en conflicto, Drift actualiza
    // únicamente esas columnas y conserva `last_success_at` y `next_offset`.
    return _db
        .into(_db.syncMetadataTable)
        .insertOnConflictUpdate(
          SyncMetadataTableCompanion.insert(
            resourceKey: resourceKey,
            status: SyncStatus.failed(kind.name),
          ),
        );
  }

  /// Se lee en una transacción para no mezclar dos estados de la base.
  Future<CatalogSnapshot> _readSnapshot(CatalogQuery query) =>
      _db.transaction(() async {
        final rows = await _select(query).get();
        // Sin filtros es más barato leer todos los tipos que listar los IDs.
        final types = await _readTypes(
          query.isRestrictive ? [for (final row in rows) row.id] : null,
        );
        final metadata = await _readMetadata();
        final localCount = query.isRestrictive
            ? await _db.pokemonTable.count().getSingle()
            : rows.length;

        return CatalogSnapshot(
          items: [for (final row in rows) _toDomain(row, types)],
          localCount: localCount,
          hasMore: metadata?.nextOffset != null,
          lastUpdated: metadata?.lastSuccessAt?.toUtc(),
        );
      });

  /// La búsqueda, los filtros y el orden se resuelven en SQLite (RNF-REN-02).
  SimpleSelectStatement<$PokemonTableTable, PokemonRow> _select(
    CatalogQuery query,
  ) {
    final statement = _db.select(_db.pokemonTable);

    // PokéAPI usa guiones: «mr mime» debe encontrar «mr-mime».
    final search = query.search.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      '-',
    );
    if (search.isNotEmpty) {
      final escaped = search.replaceAllMapped(
        RegExp(r'[\\%_]'),
        (match) => '\\${match[0]}',
      );
      statement.where((row) => row.name.like('%$escaped%', escapeChar: r'\'));
    }
    if (query.generation case final generation?) {
      statement.where((row) => row.generation.equals(generation));
    }
    for (final type in query.types) {
      statement.where(
        (row) => row.id.isInQuery(
          _db.selectOnly(_db.pokemonTypesTable)
            ..addColumns([_db.pokemonTypesTable.pokemonId])
            ..where(_db.pokemonTypesTable.typeName.equals(type)),
        ),
      );
    }

    final mode = query.descending ? OrderingMode.desc : OrderingMode.asc;
    return statement..orderBy([
      switch (query.sort) {
        CatalogSort.number => (row) => OrderingTerm(
          expression: row.nationalNumber,
          mode: mode,
          nulls: NullsOrder.last,
        ),
        CatalogSort.name => (row) => OrderingTerm(
          expression: row.name,
          mode: mode,
        ),
        CatalogSort.statTotal => (row) => OrderingTerm(
          expression: row.baseStatTotal,
          mode: mode,
          nulls: NullsOrder.last,
        ),
      },
      // Desempate estable: dos lecturas iguales dan el mismo orden.
      (row) => OrderingTerm.asc(row.id),
    ]);
  }

  Future<Map<int, PokemonSummary>> _readPokemon(List<int> ids) async {
    final rows = await (_db.select(
      _db.pokemonTable,
    )..where((row) => row.id.isIn(ids))).get();
    final types = await _readTypes(ids);
    return {for (final row in rows) row.id: _toDomain(row, types)};
  }

  /// Tipos por Pokémon, en el orden de PokéAPI. Con null lee todos.
  Future<Map<int, List<String>>> _readTypes(List<int>? ids) async {
    final query = _db.select(_db.pokemonTypesTable)
      ..orderBy([
        (row) => OrderingTerm.asc(row.pokemonId),
        (row) => OrderingTerm.asc(row.slot),
      ]);
    if (ids != null) query.where((row) => row.pokemonId.isIn(ids));

    final types = <int, List<String>>{};
    for (final row in await query.get()) {
      (types[row.pokemonId] ??= []).add(row.typeName);
    }
    return types;
  }

  static PokemonSummary _toDomain(
    PokemonRow row,
    Map<int, List<String>> types,
  ) => PokemonSummary(
    id: PokemonId(row.id),
    name: row.name,
    nationalNumber: row.nationalNumber,
    types: types[row.id] ?? const [],
    artworkUrl: _parseUri(row.artworkUrl),
    spriteUrl: _parseUri(row.spriteUrl),
    generation: row.generation,
    baseStatTotal: row.baseStatTotal,
  );

  Future<SyncMetadataRow?> _readMetadata() => (_db.select(
    _db.syncMetadataTable,
  )..where((row) => row.resourceKey.equals(resourceKey))).getSingleOrNull();

  static Uri? _parseUri(String? value) =>
      value == null ? null : Uri.tryParse(value);
}
