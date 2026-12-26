import 'dart:convert';

import '../../../core/domain/preferences_store.dart';
import '../domain/catalog_query.dart';
import '../domain/exploration_preferences.dart';

/// Guarda la consulta del catálogo como JSON en una sola preferencia.
final class StoredExplorationPreferences implements ExplorationPreferences {
  StoredExplorationPreferences(this._store);

  static const key = 'catalog_query';

  final PreferencesStore _store;

  @override
  Future<CatalogQuery> load() async {
    try {
      final stored = await _store.read(key);
      return stored == null ? const CatalogQuery() : _decode(stored);
    } on Object {
      // Una preferencia ilegible no debe impedir ver el catálogo.
      return const CatalogQuery();
    }
  }

  @override
  Future<void> save(CatalogQuery query) =>
      _store.write(key, query.isDefault ? null : _encode(query));

  static String _encode(CatalogQuery query) => jsonEncode({
    'search': query.search,
    'types': [...query.types],
    'generation': query.generation,
    'sort': query.sort.name,
    'descending': query.descending,
  });

  /// Cada campo se valida por separado: uno desconocido (por ejemplo, de otra
  /// versión) vuelve a su valor inicial sin perder los demás.
  static CatalogQuery _decode(String stored) {
    final json = jsonDecode(stored);
    if (json is! Map<String, dynamic>) return const CatalogQuery();
    final search = json['search'];
    final types = json['types'];
    final generation = json['generation'];
    return CatalogQuery(
      search: search is String ? search : '',
      types: types is List
          ? types.whereType<String>().take(CatalogQuery.maxTypes).toSet()
          : const {},
      generation: generation is int && generation > 0 ? generation : null,
      sort: CatalogSort.values.asNameMap()[json['sort']] ?? CatalogSort.number,
      descending: json['descending'] == true,
    );
  }
}
