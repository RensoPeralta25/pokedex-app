import 'dart:async';

import 'package:dart_final_project/core/data/demo_connectivity_service.dart';
import 'package:dart_final_project/core/data/demo_value.dart';
import 'package:dart_final_project/core/domain/connectivity_service.dart';
import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/core/domain/retry_policy.dart';
import 'package:dart_final_project/core/domain/sync_failure.dart';
import 'package:dart_final_project/features/catalog/data/catalog_sync_coordinator.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_repository.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_query.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_snapshot.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_sync_trigger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late DemoConnectivityService connectivity;
  late List<String> logs;

  setUp(() {
    now = DateTime.utc(2026, 12, 16, 10);
    logs = [];
    connectivity = DemoConnectivityService(ConnectivityStatus.online);
    addTearDown(connectivity.dispose);
  });

  _FakeCatalogRepository repositoryUpdatedAt(DateTime? lastUpdated) {
    final repository = _FakeCatalogRepository(
      lastUpdated: lastUpdated,
      clock: () => now,
    );
    addTearDown(repository.dispose);
    return repository;
  }

  CatalogSyncCoordinator coordinatorFor(
    CatalogRepository repository, {
    Duration staleness = const Duration(minutes: 15),
    Duration period = const Duration(hours: 1),
    RetryPolicy retryPolicy = const RetryPolicy(
      initialDelay: Duration(milliseconds: 10),
      maxDelay: Duration(milliseconds: 100),
    ),
  }) {
    final coordinator = CatalogSyncCoordinator(
      repository: repository,
      connectivity: connectivity,
      staleness: staleness,
      period: period,
      retryPolicy: retryPolicy,
      now: () => now,
      log: logs.add,
    );
    addTearDown(coordinator.dispose);
    return coordinator;
  }

  test('sin datos guardados, el arranque descarga el catálogo', () async {
    final repository = repositoryUpdatedAt(null);
    final sync = coordinatorFor(repository);

    await sync.request(CatalogSyncTrigger.appStart);
    expect(repository.refreshes, 1);
  });

  test(
    'comprueba datos vigentes al iniciar, al reconectar y a pedido (OF-20)',
    () async {
      final repository = repositoryUpdatedAt(
        now.subtract(const Duration(minutes: 5)),
      );
      final sync = coordinatorFor(repository);

      // Volver del segundo plano es el único que respeta la vigencia.
      await sync.request(CatalogSyncTrigger.appResumed);
      expect(repository.refreshes, 0);

      await sync.request(CatalogSyncTrigger.appStart);
      expect(repository.refreshes, 1);
      // La pantalla repite el pedido del arranque: no se comprueba dos veces.
      await sync.request(CatalogSyncTrigger.appStart);
      expect(repository.refreshes, 1);

      await sync.request(CatalogSyncTrigger.manual);
      expect(repository.refreshes, 2);
      await sync.request(CatalogSyncTrigger.reconnect);
      expect(repository.refreshes, 3);
    },
  );

  test('abrir un detalle comprueba solo ese Pokémon, sin repetirlo', () async {
    final repository = repositoryUpdatedAt(now);
    repository.gate = Completer<void>();
    final sync = coordinatorFor(repository);

    final checks = [
      sync.verifyPokemon(PokemonId(25)),
      sync.verifyPokemon(PokemonId(25)),
      sync.verifyPokemon(PokemonId(4)),
    ];
    repository.gate!.complete();
    await Future.wait(checks);
    expect(repository.verified, [PokemonId(25), PokemonId(4)]);
    expect(repository.refreshes, 0);

    // Un fallo no llega a la pantalla y no impide volver a comprobar.
    repository.failure = const SyncFailure(SyncFailureKind.timeout);
    await sync.verifyPokemon(PokemonId(25));
    repository.failure = null;
    await sync.verifyPokemon(PokemonId(25));
    expect(repository.verified, hasLength(4));
  });

  test('la vigencia se lee de la base local tras cada descarga', () async {
    final repository = repositoryUpdatedAt(
      now.subtract(const Duration(minutes: 20)),
    );
    final sync = coordinatorFor(repository);

    await sync.request(CatalogSyncTrigger.appResumed);
    expect(repository.refreshes, 1);

    // La descarga actualizó `lastUpdated`: los datos vuelven a estar vigentes.
    await sync.request(CatalogSyncTrigger.appResumed);
    expect(repository.refreshes, 1);

    now = now.add(const Duration(minutes: 15));
    await sync.request(CatalogSyncTrigger.appResumed);
    expect(repository.refreshes, 2);
  });

  test('solicitudes simultáneas comparten una sola descarga', () async {
    final repository = repositoryUpdatedAt(null);
    final gate = Completer<void>();
    repository.gate = gate;
    final sync = coordinatorFor(repository);

    final requests = [
      sync.request(CatalogSyncTrigger.appStart),
      sync.request(CatalogSyncTrigger.reconnect),
      sync.request(CatalogSyncTrigger.appResumed),
      sync.request(CatalogSyncTrigger.manual),
    ];
    await _settle();
    expect(repository.refreshes, 1);

    gate.complete();
    await Future.wait(requests);
    expect(repository.refreshes, 1);

    // Terminada la descarga, un nuevo pedido del usuario sí descarga.
    repository.gate = null;
    await sync.request(CatalogSyncTrigger.manual);
    expect(repository.refreshes, 2);
  });

  test('sin conexión solo descarga si lo pide el usuario', () async {
    connectivity.set(ConnectivityStatus.offline);
    final repository = repositoryUpdatedAt(
      now.subtract(const Duration(hours: 1)),
    );
    final sync = coordinatorFor(repository)..start();
    await _settle();
    expect(repository.refreshes, 0);

    await sync.verifyPokemon(PokemonId(1));
    await sync.request(CatalogSyncTrigger.appResumed);
    expect(repository.refreshes, 0);
    expect(repository.verified, isEmpty);

    await sync.request(CatalogSyncTrigger.manual);
    expect(repository.refreshes, 1);
  });

  test('al recuperar el servicio sincroniza sin intervención', () async {
    final repository = repositoryUpdatedAt(now);
    coordinatorFor(repository).start();
    await _settle();
    expect(repository.refreshes, 1);

    connectivity.set(ConnectivityStatus.offline);
    await _settle();
    connectivity.set(ConnectivityStatus.online);
    await _settle();
    expect(repository.refreshes, 2);

    connectivity.set(ConnectivityStatus.serviceUnavailable);
    await _settle();
    connectivity.set(ConnectivityStatus.online);
    await _settle();
    expect(repository.refreshes, 3);
  });

  test('la revisión periódica solo descarga con servicio en línea', () async {
    final repository = repositoryUpdatedAt(now);
    coordinatorFor(
      repository,
      staleness: Duration.zero,
      period: const Duration(milliseconds: 20),
    ).start();

    await Future<void>.delayed(const Duration(milliseconds: 90));
    // Arranque más, al menos, dos revisiones periódicas.
    expect(repository.refreshes, greaterThanOrEqualTo(3));

    connectivity.set(ConnectivityStatus.serviceUnavailable);
    await _settle();
    final beforeOutage = repository.refreshes;
    await Future<void>.delayed(const Duration(milliseconds: 90));
    expect(repository.refreshes, beforeOutage);
  });

  test('un fallo llega a quien lo pidió y no bloquea los reintentos', () async {
    final repository = repositoryUpdatedAt(null)
      ..failure = StateError('Servicio no disponible');
    final sync = coordinatorFor(repository);

    await expectLater(
      sync.request(CatalogSyncTrigger.manual),
      throwsStateError,
    );
    // Los disparadores automáticos no propagan el fallo.
    await expectLater(
      sync.requestQuietly(CatalogSyncTrigger.manual),
      completes,
    );

    repository.failure = null;
    await sync.request(CatalogSyncTrigger.manual);
    expect(repository.refreshes, 3);
  });

  group('reintentos (PKD-12)', () {
    test('un fallo transitorio se reintenta con backoff', () async {
      final repository = repositoryUpdatedAt(null)
        ..failNext.addAll(const [
          SyncFailure(SyncFailureKind.timeout),
          SyncFailure(SyncFailureKind.serviceUnavailable),
        ]);
      final sync = coordinatorFor(repository);

      await expectLater(
        sync.request(CatalogSyncTrigger.manual),
        throwsA(isA<SyncFailure>()),
      );
      expect(repository.refreshes, 1);

      // Reintentos a los 10 ms y a los 20 ms; el tercero funciona.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(repository.refreshes, 3);
      expect(logs, contains(contains('intento 2 de 4 en 10 ms')));
      expect(logs, contains(contains('intento 3 de 4 en 20 ms')));
      expect(logs.last, 'Catálogo sincronizado');
    });

    test('se detiene al alcanzar el máximo de intentos', () async {
      final repository = repositoryUpdatedAt(null)
        ..failure = const SyncFailure(SyncFailureKind.serviceUnavailable);
      final sync = coordinatorFor(
        repository,
        retryPolicy: const RetryPolicy(
          maxAttempts: 3,
          initialDelay: Duration(milliseconds: 10),
        ),
      );

      await sync.requestQuietly(CatalogSyncTrigger.manual);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(repository.refreshes, 3);
      expect(logs.last, contains('límite de 3 intentos'));
    });

    test('un fallo que no es transitorio no se reintenta', () async {
      final repository = repositoryUpdatedAt(null)
        ..failure = const SyncFailure(SyncFailureKind.graphql);
      final sync = coordinatorFor(repository);

      await sync.requestQuietly(CatalogSyncTrigger.manual);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(repository.refreshes, 1);
      expect(logs.last, contains('no se reintenta'));
    });

    test('sin conexión espera la reconexión en vez de reintentar', () async {
      final repository = repositoryUpdatedAt(now)
        ..failNext.add(const SyncFailure(SyncFailureKind.noConnection));
      // La comprobación del arranque es la que falla por falta de red.
      coordinatorFor(repository).start();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(repository.refreshes, 1);

      connectivity.set(ConnectivityStatus.offline);
      await _settle();
      connectivity.set(ConnectivityStatus.online);
      await _settle();
      expect(repository.refreshes, 2);
    });

    test('el límite de tasa respeta la espera que pide el servicio', () async {
      final repository = repositoryUpdatedAt(null)
        ..failNext.add(
          const SyncFailure(
            SyncFailureKind.rateLimited,
            retryAfter: Duration(milliseconds: 80),
          ),
        );
      final sync = coordinatorFor(repository);

      await sync.requestQuietly(CatalogSyncTrigger.manual);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(repository.refreshes, 1);

      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(repository.refreshes, 2);
    });

    test('el usuario no espera el backoff; los automáticos sí', () async {
      final repository = repositoryUpdatedAt(null)
        ..failNext.add(const SyncFailure(SyncFailureKind.timeout));
      final sync = coordinatorFor(
        repository,
        retryPolicy: const RetryPolicy(initialDelay: Duration(seconds: 30)),
      );

      await sync.requestQuietly(CatalogSyncTrigger.manual);
      expect(repository.refreshes, 1);

      // Los datos siguen vencidos, pero ya hay un reintento programado.
      await sync.request(CatalogSyncTrigger.periodic);
      await sync.request(CatalogSyncTrigger.appResumed);
      expect(repository.refreshes, 1);

      await sync.request(CatalogSyncTrigger.manual);
      expect(repository.refreshes, 2);
    });
  });

  test('después de liberarlo no vuelve a sincronizar', () async {
    final repository = repositoryUpdatedAt(null);
    final sync = coordinatorFor(repository)..start();
    await _settle();
    final beforeDispose = repository.refreshes;

    await sync.dispose();
    connectivity.set(ConnectivityStatus.offline);
    connectivity.set(ConnectivityStatus.online);
    await sync.request(CatalogSyncTrigger.manual);
    await _settle();
    expect(repository.refreshes, beforeDispose);
  });
}

/// Deja correr las tareas pendientes de la cola de eventos.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

/// Repositorio en memoria que, como el real, publica la fecha de la última
/// descarga exitosa en `lastUpdated`.
final class _FakeCatalogRepository extends Fake implements CatalogRepository {
  _FakeCatalogRepository({required DateTime? lastUpdated, required this.clock})
    : _catalog = DemoValue(
        CatalogSnapshot(items: [], hasMore: false, lastUpdated: lastUpdated),
      );

  final DemoValue<CatalogSnapshot> _catalog;
  final DateTime Function() clock;
  int refreshes = 0;
  final verified = <PokemonId>[];

  /// Si existe, la descarga espera a que se complete.
  Completer<void>? gate;

  /// Si existe, la descarga falla con este error.
  Object? failure;

  /// Errores para las próximas descargas, uno por intento, antes de [failure].
  final failNext = <Object>[];

  @override
  Stream<CatalogSnapshot> watchCatalog([
    CatalogQuery query = const CatalogQuery(),
  ]) => _catalog.watch();

  @override
  Future<void> refresh() async {
    refreshes++;
    await gate?.future;
    if (failNext.isNotEmpty) throw failNext.removeAt(0);
    if (failure case final error?) throw error;
    _catalog.update(
      CatalogSnapshot(items: [], hasMore: false, lastUpdated: clock()),
    );
  }

  @override
  Future<void> refreshPokemon(PokemonId id) async {
    verified.add(id);
    await gate?.future;
    if (failure case final error?) throw error;
  }

  Future<void> dispose() => _catalog.dispose();
}
