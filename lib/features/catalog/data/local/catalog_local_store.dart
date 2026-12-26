import '../../../../core/domain/pokemon_id.dart';
import '../../../../core/domain/sync_failure.dart';
import '../../domain/catalog_query.dart';
import '../../domain/catalog_snapshot.dart';
import '../../domain/pokemon_summary.dart';
import 'catalog_correction.dart';

/// Operaciones que el adaptador de persistencia de KAN-8 debe proporcionar.
abstract interface class CatalogLocalStore {
  /// Emite el catálogo actual y los cambios después de cada escritura exitosa.
  Stream<CatalogSnapshot> watchCatalog([
    CatalogQuery query = const CatalogQuery(),
  ]);

  /// Emite un Pokémon guardado y sus cambios; null si no existe.
  Stream<PokemonSummary?> watchPokemon(PokemonId id);

  /// Falso hasta que termina la primera descarga.
  Future<bool> hasSynced();

  /// Devuelve null antes de la primera descarga o al agotar el catálogo.
  Future<int?> readNextOffset();

  /// Inserta o actualiza por PokemonId y conserva los demás registros.
  ///
  /// Los registros, el desplazamiento y la fecha se guardan en una transacción.
  /// Si falla, se conserva toda la vista anterior y no se emiten cambios.
  /// Devuelve los registros que ya existían y se restauraron.
  Future<List<CatalogCorrection>> upsertPage({
    required List<PokemonSummary> items,
    required int? nextOffset,
    required DateTime updatedAt,
  });

  /// Escribe solo los registros que faltan o difieren de [items], sin tocar los
  /// metadatos. Devuelve los que existían con otros valores.
  Future<List<CatalogCorrection>> reconcile({
    required List<PokemonSummary> items,
    required DateTime updatedAt,
  });

  /// Registra que la comprobación completa terminó bien.
  Future<void> completeSync({
    required int? nextOffset,
    required DateTime updatedAt,
  });

  /// Registra el tipo del último fallo de sincronización. No toca registros,
  /// fecha de última sincronización ni desplazamiento: la vista anterior sigue
  /// siendo válida.
  Future<void> recordSyncFailure(SyncFailureKind kind);
}
