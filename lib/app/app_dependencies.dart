import 'dart:async';

import 'package:drift_flutter/drift_flutter.dart';

import '../core/data/api_connectivity_service.dart';
import '../core/data/demo_connectivity_service.dart';
import '../core/data/drift_preferences_store.dart';
import '../core/data/memory_preferences_store.dart';
import '../core/data/poke_api_endpoint.dart';
import '../core/data/pokedex_image_cache.dart';
import '../core/data/sync_activity_tracker.dart';
import '../core/database/app_database.dart';
import '../core/domain/connectivity_service.dart';
import '../core/domain/preferences_store.dart';
import '../core/domain/sync_activity_monitor.dart';
import '../features/catalog/data/catalog_image_prefetcher.dart';
import '../features/catalog/data/catalog_sync_coordinator.dart';
import '../features/catalog/data/demo_catalog_repository.dart';
import '../features/catalog/data/local/drift_catalog_local_store.dart';
import '../features/catalog/data/observable_catalog_repository.dart';
import '../features/catalog/data/remote/poke_api_catalog_source.dart';
import '../features/catalog/data/remote/poke_api_graphql_client.dart';
import '../features/catalog/data/stored_exploration_preferences.dart';
import '../features/catalog/domain/catalog_repository.dart';
import '../features/catalog/domain/exploration_preferences.dart';
import '../features/favorites/data/demo_favorites_repository.dart';
import '../features/favorites/data/local/drift_favorites_repository.dart';
import '../features/favorites/domain/favorites_repository.dart';
import '../features/settings/data/stored_theme_preference.dart';
import '../features/settings/presentation/theme_controller.dart';
import '../features/trivia/data/demo_trivia_progress_repository.dart';
import '../features/trivia/data/local/drift_trivia_progress_repository.dart';
import '../features/trivia/data/local_trivia_source.dart';
import '../features/trivia/domain/trivia_pokemon.dart';
import '../features/trivia/domain/trivia_progress.dart';

/// Punto de composición: las pantallas reciben contratos, no crean servicios.
final class AppDependencies {
  AppDependencies({
    required this.catalog,
    required this.favorites,
    required this.connectivity,
    SyncActivityMonitor? syncActivity,
    PreferencesStore? preferences,
    TriviaPokemonSource? trivia,
    TriviaProgressRepository? triviaProgress,
    CatalogSyncCoordinator? catalogSync,
  }) : syncActivity = syncActivity ?? SyncActivityTracker(),
       preferences = preferences ?? MemoryPreferencesStore(),
       trivia =
           trivia ??
           LocalTriviaSource(catalog: catalog, isCached: (_) async => true),
       triviaProgress = triviaProgress ?? DemoTriviaProgressRepository() {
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
      preferences: DriftPreferencesStore(database),
      trivia: LocalTriviaSource.forCache(
        catalog: catalog,
        cache: PokedexImageCache.instance,
      ),
      triviaProgress: DriftTriviaProgressRepository(database),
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
  final PreferencesStore preferences;

  /// Tema activo. `main` llama a [ThemeController.restore] al arrancar.
  late final ThemeController theme = ThemeController(
    StoredThemePreference(preferences),
  );
  final TriviaPokemonSource trivia;
  final TriviaProgressRepository triviaProgress;

  /// Búsqueda, filtros y orden del catálogo entre sesiones.
  late final ExplorationPreferences exploration = StoredExplorationPreferences(
    preferences,
  );

  /// Dueño de la política de sincronización del catálogo. Hay que llamar a
  /// [CatalogSyncCoordinator.start] para activar los disparadores automáticos.
  late final CatalogSyncCoordinator catalogSync;

  /// Libera el coordinador; los demás servicios viven lo que el proceso.
  Future<void> dispose() => catalogSync.dispose();
}
