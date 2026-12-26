import 'dart:async';

import 'package:drift_flutter/drift_flutter.dart';

import '../core/data/api_connectivity_service.dart';
import '../core/data/demo_connectivity_service.dart';
import '../core/data/poke_api_endpoint.dart';
import '../core/data/pokedex_image_cache.dart';
import '../core/data/sync_activity_tracker.dart';
import '../core/database/app_database.dart';
import '../core/domain/connectivity_service.dart';
import '../core/domain/sync_activity_monitor.dart';
import '../features/catalog/data/catalog_image_prefetcher.dart';
import '../features/catalog/data/catalog_sync_coordinator.dart';
import '../features/catalog/data/demo_catalog_repository.dart';
import '../features/catalog/data/local/drift_catalog_local_store.dart';
import '../features/catalog/data/observable_catalog_repository.dart';
import '../features/catalog/data/remote/poke_api_catalog_source.dart';
import '../features/catalog/data/remote/poke_api_graphql_client.dart';
import '../features/catalog/domain/catalog_repository.dart';
import '../features/favorites/data/demo_favorites_repository.dart';
import '../features/favorites/data/local/drift_favorites_repository.dart';
import '../features/favorites/domain/favorites_repository.dart';

/// Punto de composición: las pantallas reciben contratos, no crean servicios.
final class AppDependencies {
  AppDependencies({
    required this.catalog,
    required this.favorites,
    required this.connectivity,
    SyncActivityMonitor? syncActivity,
    CatalogSyncCoordinator? catalogSync,
  }) : syncActivity = syncActivity ?? SyncActivityTracker() {
    // Se arma aquí y no en la lista de inicializadores porque necesita el
    // catálogo y la conectividad ya asignados.
    this.catalogSync =
        catalogSync ??
        CatalogSyncCoordinator(repository: catalog, connectivity: connectivity);
  }

  factory AppDependencies.production() {
    final database = AppDatabase(driftDatabase(name: 'pokedex'));
    final syncActivity = SyncActivityTracker();
    final connectivity = ApiConnectivityService.forDevice(pokeApiEndpoint);
    final catalog = ObservableCatalogRepository(
      remote: PokeApiCatalogSource(
        request: PokeApiGraphqlClient(endpoint: pokeApiEndpoint).query,
      ),
      local: DriftCatalogLocalStore(database),
      activity: syncActivity,
      images: CacheImagePrefetcher.forCache(PokedexImageCache.instance),
      // Una descarga fallida adelanta la comprobación del servicio.
      onFailure: (_) => unawaited(connectivity.recheck()),
    );
    return AppDependencies(
      catalog: catalog,
      favorites: DriftFavoritesRepository(database),
      connectivity: connectivity,
      syncActivity: syncActivity,
      catalogSync: CatalogSyncCoordinator(
        repository: catalog,
        connectivity: connectivity,
      ),
    );
  }

  factory AppDependencies.demo() => AppDependencies(
    catalog: DemoCatalogRepository(),
    favorites: DemoFavoritesRepository(),
    connectivity: DemoConnectivityService(),
  );

  final CatalogRepository catalog;
  final FavoritesRepository favorites;
  final ConnectivityService connectivity;
  final SyncActivityMonitor syncActivity;

  /// Dueño de la política de sincronización del catálogo. Hay que llamar a
  /// [CatalogSyncCoordinator.start] para activar los disparadores automáticos.
  late final CatalogSyncCoordinator catalogSync;

  /// Libera el coordinador; los demás servicios viven lo que el proceso.
  Future<void> dispose() => catalogSync.dispose();
}
