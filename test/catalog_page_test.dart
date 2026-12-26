import 'dart:async';

import 'package:dart_final_project/app/app_dependencies.dart';
import 'package:dart_final_project/app/pokedex_app.dart';
import 'package:dart_final_project/core/data/demo_connectivity_service.dart';
import 'package:dart_final_project/core/domain/connectivity_service.dart';
import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/core/domain/sync_failure.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_repository.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_query.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_snapshot.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_sync.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_sync_trigger.dart';
import 'package:dart_final_project/features/catalog/domain/pokemon_summary.dart';
import 'package:dart_final_project/features/catalog/presentation/catalog_page.dart';
import 'package:dart_final_project/features/catalog/presentation/pokemon_catalog_card.dart';
import 'package:dart_final_project/features/favorites/data/demo_favorites_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  _reconnectionTests();
  _syncTests();

  testWidgets('muestra carga hasta que llega el catálogo vacío', (
    tester,
  ) async {
    final snapshots = StreamController<CatalogSnapshot>();
    addTearDown(snapshots.close);
    final repository = _CatalogRepository(watch: () => snapshots.stream);

    await tester.pumpWidget(
      MaterialApp(home: CatalogPage(repository: repository)),
    );
    expect(find.bySemanticsLabel('Cargando catálogo'), findsOneWidget);

    snapshots.add(CatalogSnapshot(items: [], hasMore: false));
    await tester.pumpAndSettle();
    expect(find.text('No hay Pokémon disponibles.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('reintenta tras un error de lectura o de actualización', (
    tester,
  ) async {
    var refreshed = 0;
    final repository = _CatalogRepository(
      watch: () => refreshed == 2
          ? Stream.value(_snapshot())
          : Stream.error(StateError('Fallo de lectura')),
      refreshCatalog: () async {
        refreshed++;
        if (refreshed == 1) throw StateError('Fallo de actualización');
      },
    );

    await tester.pumpWidget(
      MaterialApp(home: CatalogPage(repository: repository)),
    );
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cargar el catálogo.'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Venusaur'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    expect(refreshed, 2);
  });

  testWidgets(
    'adapta la cuadrícula y presenta el número nacional y los tipos',
    (tester) async {
      final repository = _CatalogRepository(
        watch: () => Stream.value(_snapshot()),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.binding.setSurfaceSize(const Size(320, 640));
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: CatalogPage(repository: repository),
        ),
      );
      await tester.pumpAndSettle();

      final grid = find.byType(SliverGrid);
      final narrow =
          tester.widget<SliverGrid>(grid).gridDelegate
              as SliverGridDelegateWithFixedCrossAxisCount;
      expect(narrow.crossAxisCount, 1);
      expect(find.text('#003'), findsOneWidget);
      expect(find.text('Planta · Veneno'), findsOneWidget);
      expect(find.byIcon(Icons.catching_pokemon), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(const Size(1000, 640));
      await tester.pumpAndSettle();
      final wide =
          tester.widget<SliverGrid>(grid).gridDelegate
              as SliverGridDelegateWithFixedCrossAxisCount;
      expect(wide.crossAxisCount, greaterThan(narrow.crossAxisCount));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('permite navegar durante la actualización inicial', (
    tester,
  ) async {
    final pending = Completer<void>();
    var refreshes = 0;
    final repository = _CatalogRepository(
      watch: () => Stream.value(CatalogSnapshot(items: [], hasMore: false)),
      refreshCatalog: () {
        refreshes++;
        return pending.future;
      },
    );
    final favorites = DemoFavoritesRepository();
    addTearDown(favorites.dispose);
    await tester.pumpWidget(
      PokedexApp(
        dependencies: AppDependencies(
          catalog: repository,
          favorites: favorites,
          connectivity: DemoConnectivityService(),
        ),
      ),
    );
    await tester.pump();
    expect(refreshes, 1);
    await tester.pump();
    expect(find.bySemanticsLabel('Cargando catálogo'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.quiz_outlined));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Trivia Pokémon'), findsOneWidget);
    expect(pending.isCompleted, isFalse);
    pending.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('una página fallida conserva tarjetas y permite reintentar', (
    tester,
  ) async {
    final snapshots = StreamController<CatalogSnapshot>();
    addTearDown(snapshots.close);
    var requests = 0;
    var pending = Completer<void>();
    final repository = _CatalogRepository(
      watch: () => snapshots.stream,
      loadPage: () {
        requests++;
        return pending.future;
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: CatalogPage(repository: repository)),
    );
    snapshots.add(CatalogSnapshot(items: _snapshot().items, hasMore: true));
    await tester.pumpAndSettle();

    final load = find.text('Cargar más');
    await tester.tap(load);
    await tester.tap(load); // Segundo toque antes de reconstruir el botón.
    await tester.pump();
    expect(requests, 1);
    expect(find.text('Venusaur'), findsOneWidget);
    expect(find.bySemanticsLabel('Cargando más Pokémon'), findsOneWidget);

    pending.completeError(StateError('Fallo de página'));
    await tester.pumpAndSettle();
    expect(find.text('Venusaur'), findsOneWidget);
    expect(find.text('No se pudo cargar la siguiente página.'), findsOneWidget);

    pending = Completer<void>();
    await tester.tap(find.text('Reintentar página'));
    await tester.pump();
    expect(requests, 2);
    pending.complete();
    await tester.pump();
    // El Future indica que la operación terminó. Solo el stream agrega datos.
    expect(find.text('Pikachu'), findsNothing);

    snapshots.add(
      CatalogSnapshot(
        items: [
          ..._snapshot().items,
          PokemonSummary(id: PokemonId(25), name: 'Pikachu'),
        ],
        hasMore: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pikachu'), findsOneWidget);
    expect(find.text('Venusaur'), findsOneWidget);
    expect(load, findsNothing);
  });
}

void _reconnectionTests() {
  testWidgets('actualiza solo al recuperar la conexión, no al arrancar', (
    tester,
  ) async {
    var refreshes = 0;
    final connectivity = DemoConnectivityService();
    addTearDown(connectivity.dispose);
    final repository = _CatalogRepository(
      watch: () => Stream.value(_snapshot()),
      refreshCatalog: () async => refreshes++,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CatalogPage(repository: repository, connectivity: connectivity),
      ),
    );
    await tester.pumpAndSettle();
    expect(refreshes, 1);

    connectivity.set(ConnectivityStatus.online);
    await tester.pumpAndSettle();
    expect(refreshes, 1);

    connectivity.set(ConnectivityStatus.offline);
    await tester.pumpAndSettle();
    connectivity.set(ConnectivityStatus.online);
    await tester.pumpAndSettle();
    expect(refreshes, 2);

    connectivity.set(ConnectivityStatus.serviceUnavailable);
    await tester.pumpAndSettle();
    connectivity.set(ConnectivityStatus.online);
    await tester.pumpAndSettle();
    expect(refreshes, 3);
    expect(
      tester
          .widget<PokemonCatalogCard>(find.byType(PokemonCatalogCard))
          .imageGeneration,
      2,
    );
  });
}

void _syncTests() {
  testWidgets('con coordinador, la pantalla delega cada pedido con su motivo', (
    tester,
  ) async {
    var refreshes = 0;
    final sync = _RecordingSync();
    final repository = _CatalogRepository(
      watch: () => Stream.value(_snapshot()),
      refreshCatalog: () async => refreshes++,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CatalogPage(repository: repository, sync: sync),
      ),
    );
    await tester.pumpAndSettle();
    expect(sync.triggers, [CatalogSyncTrigger.appStart]);

    // Actualización manual: arrastrar la cuadrícula hacia abajo.
    await tester.fling(find.text('Venusaur'), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(sync.triggers.last, CatalogSyncTrigger.manual);

    await tester.tap(find.text('Venusaur'));
    await tester.pumpAndSettle();
    expect(sync.verified, [PokemonId(10033)]);

    // La decisión de descargar es del coordinador, no de la pantalla.
    expect(refreshes, 0);
  });

  testWidgets('el detalle abierto refleja un dato restaurado en la base', (
    tester,
  ) async {
    final repository = _DetailRepository();
    addTearDown(repository.dispose);
    repository.saved.value = 'alterado';
    await tester.pumpWidget(
      MaterialApp(home: CatalogPage(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('alterado'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Detalle de alterado'), findsOneWidget);

    repository.saved.value = 'pikachu';
    await tester.pumpAndSettle();
    expect(find.textContaining('Detalle de pikachu'), findsOneWidget);
  });

  testWidgets('explica el tipo de fallo junto al mensaje general', (
    tester,
  ) async {
    final repository = _CatalogRepository(
      watch: () => Stream.value(CatalogSnapshot(items: [], hasMore: false)),
      refreshCatalog: () async =>
          throw const SyncFailure(SyncFailureKind.timeout),
    );

    await tester.pumpWidget(
      MaterialApp(home: CatalogPage(repository: repository)),
    );
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cargar el catálogo.'), findsOneWidget);
    expect(find.text('PokéAPI tardó demasiado en responder.'), findsOneWidget);
  });
}

CatalogSnapshot _snapshot() => CatalogSnapshot(
  items: [
    PokemonSummary(
      id: PokemonId(10033),
      nationalNumber: 3,
      name: 'Venusaur',
      types: ['grass', 'poison'],
    ),
  ],
  hasMore: false,
);

final class _CatalogRepository extends Fake implements CatalogRepository {
  _CatalogRepository({required this.watch, this.refreshCatalog, this.loadPage});

  final Stream<CatalogSnapshot> Function() watch;
  final Future<void> Function()? refreshCatalog;
  final Future<void> Function()? loadPage;

  @override
  Stream<CatalogSnapshot> watchCatalog([
    CatalogQuery query = const CatalogQuery(),
  ]) => watch();

  @override
  Stream<PokemonSummary?> watchPokemon(PokemonId id) => watch().map(
    (catalog) => catalog.items.where((p) => p.id == id).firstOrNull,
  );

  @override
  Future<void> refresh() async {
    await refreshCatalog?.call();
  }

  @override
  Future<void> loadNextPage() async {
    await loadPage?.call();
  }
}

/// Registra los motivos sin descargar nada.
final class _RecordingSync implements CatalogSync {
  final triggers = <CatalogSyncTrigger>[];

  @override
  Future<void> request(CatalogSyncTrigger trigger) async =>
      triggers.add(trigger);

  @override
  Future<void> requestQuietly(CatalogSyncTrigger trigger) => request(trigger);

  final verified = <PokemonId>[];

  @override
  Future<void> verifyPokemon(PokemonId id) async => verified.add(id);
}

/// Un Pokémon cuyo nombre cambia en la base mientras se ve su detalle.
final class _DetailRepository extends Fake implements CatalogRepository {
  final saved = ValueNotifier('');

  PokemonSummary _read() =>
      PokemonSummary(id: PokemonId(25), name: saved.value);

  @override
  Stream<CatalogSnapshot> watchCatalog([
    CatalogQuery query = const CatalogQuery(),
  ]) =>
      watchPokemon(PokemonId(25))
          .map((pokemon) => CatalogSnapshot(items: [pokemon!], hasMore: false));

  @override
  Stream<PokemonSummary?> watchPokemon(PokemonId id) =>
      Stream.multi((listener) {
        void emit() => listener.add(_read());
        emit();
        saved.addListener(emit);
        listener.onCancel = () => saved.removeListener(emit);
      });

  @override
  Future<void> refresh() async {}

  void dispose() => saved.dispose();
}
