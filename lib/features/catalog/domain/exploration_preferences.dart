import 'catalog_query.dart';

/// Recuerda la búsqueda, los filtros y el orden entre sesiones (RF-FIL-04).
abstract interface class ExplorationPreferences {
  /// La última consulta guardada, o la inicial si no hay o no se puede leer.
  Future<CatalogQuery> load();

  /// Guardar la consulta inicial borra la preferencia.
  Future<void> save(CatalogQuery query);
}
