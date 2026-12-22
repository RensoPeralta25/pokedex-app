/// Criterio de orden del catálogo (RF-FIL-03).
enum CatalogSort { number, name, statTotal }

/// Búsqueda, filtros y orden que se aplican sobre los datos locales.
final class CatalogQuery {
  const CatalogQuery({
    this.search = '',
    this.types = const {},
    this.generation,
    this.sort = CatalogSort.number,
    this.descending = false,
  });

  /// Un Pokémon tiene como máximo dos tipos: filtrar por más no da resultados.
  static const maxTypes = 2;

  final String search;

  /// Con dos tipos se exigen ambos: planta y veneno, no planta o veneno.
  final Set<String> types;

  /// Generación en la que apareció la especie; null para todas.
  final int? generation;
  final CatalogSort sort;
  final bool descending;

  bool get hasFilters => types.isNotEmpty || generation != null;

  /// Verdadero si oculta algún Pokémon; el orden no oculta nada.
  bool get isRestrictive => search.trim().isNotEmpty || hasFilters;

  bool get isDefault => this == const CatalogQuery();

  CatalogQuery copyWith({
    String? search,
    Set<String>? types,
    int? Function()? generation,
    CatalogSort? sort,
    bool? descending,
  }) => CatalogQuery(
    search: search ?? this.search,
    types: types ?? this.types,
    generation: generation == null ? this.generation : generation(),
    sort: sort ?? this.sort,
    descending: descending ?? this.descending,
  );

  @override
  bool operator ==(Object other) =>
      other is CatalogQuery &&
      other.search == search &&
      other.types.length == types.length &&
      other.types.containsAll(types) &&
      other.generation == generation &&
      other.sort == sort &&
      other.descending == descending;

  @override
  int get hashCode => Object.hash(
    search,
    Object.hashAllUnordered(types),
    generation,
    sort,
    descending,
  );
}
