import 'pokemon_summary.dart';

/// Vista inmutable de los elementos disponibles, no una respuesta de red.
final class CatalogSnapshot {
  CatalogSnapshot({
    required List<PokemonSummary> items,
    required this.hasMore,
    this.lastUpdated,
    int? localCount,
  }) : localCount = localCount ?? items.length,
       items = List.unmodifiable(items);

  final List<PokemonSummary> items;

  /// Pokémon guardados en total, antes de aplicar búsqueda y filtros.
  final int localCount;

  /// Verdadero mientras el catálogo local sea parcial.
  final bool hasMore;
  final DateTime? lastUpdated;
}
