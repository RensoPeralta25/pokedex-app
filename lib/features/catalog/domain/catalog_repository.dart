import '../../../core/domain/pokemon_id.dart';
import 'catalog_snapshot.dart';
import 'pokemon_summary.dart';

abstract interface class CatalogRepository {
  /// Cada suscriptor recibe la vista actual y sus cambios posteriores.
  /// La implementación real leerá desde persistencia local.
  Stream<CatalogSnapshot> watchCatalog();

  /// Emite un Pokémon guardado y sus cambios; null si no está en la base.
  Stream<PokemonSummary?> watchPokemon(PokemonId id);

  /// Compara lo descargado con PokéAPI y restaura lo que difiera (OF-19). La
  /// primera vez descarga la página inicial. No borra datos si falla.
  /// Los cambios se entregan mediante [watchCatalog]; los errores, por el Future.
  Future<void> refresh();

  /// Compara un solo Pokémon con PokéAPI y lo restaura si difiere.
  Future<void> refreshPokemon(PokemonId id);

  /// Agrega la siguiente página sin duplicar IDs. Sin efecto si no hay más.
  /// Los fallos se comunican por el Future; no invalidan la vista anterior.
  Future<void> loadNextPage();
}
