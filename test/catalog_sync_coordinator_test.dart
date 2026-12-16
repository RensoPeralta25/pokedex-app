import 'dart:async';

import 'package:dart_final_project/core/data/demo_connectivity_service.dart';
import 'package:dart_final_project/core/data/demo_value.dart';
import 'package:dart_final_project/core/domain/connectivity_service.dart';
import 'package:dart_final_project/features/catalog/data/catalog_sync_coordinator.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_repository.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_snapshot.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_sync_trigger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late DemoConnectivityService connectivity;

  setUp(() {
    now = DateTime.utc(2026, 12, 16, 10);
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
  }) {
    final coordinator = CatalogSyncCoordinator(
      repository: repository,
      connectivity: connectivity,
      staleness: staleness,
      period: period,
      now: () => now,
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
    'con datos vigentes solo el usuario y la reconexión fuerzan la descarga',
    () async {
      final repository = repositoryUpdatedAt(
        now.subtract(const Duration(minutes: 5)),
      );
      final sync = coordinatorFor(repository);

      await sync.request(CatalogSyncTrigger.appStart);
      await sync.request(CatalogSyncTrigger.appResumed);
      await sync.request(CatalogSyncTrigger.detailOpened);
      expect(repository.refreshes, 0);

      await sync.request(CatalogSyncTrigger.manual);
      expect(repository.refreshes, 1);
      await sync.request(CatalogSyncTrigger.reconnect);
      expect(repository.refreshes, 2);
    },
  );

  test('la vigencia se lee de la base local tras cada descarga', () async {
    final repository = repositoryUpdatedAt(
      now.subtract(const Duration(minutes: 20)),
    );
    final sync = coordinatorFor(repository);

    await sync.request(CatalogSyncTrigger.detailOpened);
    expect(repository.refreshes, 1);

    // La descarga actualizó `lastUpdated`: los datos vuelven a estar vigentes.
    await sync.request(CatalogSyncTrigger.detailOpened);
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
      sync.request(CatalogSyncTrigger.detailOpened),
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

    await sync.request(CatalogSyncTrigger.detailOpened);
    await sync.request(CatalogSyncTrigger.appResumed);
    expect(repository.refreshes, 0);

    await sync.request(CatalogSyncTrigger.manual);
    expect(repository.refreshes, 1);
  });

  test('al recuperar el servicio sincroniza sin intervención', () async {
    // Datos vigentes: el arranque no descarga y la reconexión sí.
    final repository = repositoryUpdatedAt(now);
    coordinatorFor(repository).start();
    await _settle();
    expect(repository.refreshes, 0);

    connectivity.set(ConnectivityStatus.offline);
    await _settle();
    connectivity.set(ConnectivityStatus.online);
    await _settle();
    expect(repository.refreshes, 1);

    connectivity.set(ConnectivityStatus.serviceUnavailable);
    await _settle();
    connectivity.set(ConnectivityStatus.online);
    await _settle();
    expect(repository.refreshes, 2);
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
final class _FakeCatalogRepository implements CatalogRepository {
  _FakeCatalogRepository({
    required DateTime? lastUpdated,
    required DateTime Function() clock,
  }) : _clock = clock,
       _catalog = DemoValue(
         CatalogSnapshot(items: [], hasMore: false, lastUpdated: lastUpdated),
       );

  final DemoValue<CatalogSnapshot> _catalog;
  final DateTime Function() _clock;
  int refreshes = 0;

  /// Si existe, la descarga espera a que se complete.
  Completer<void>? gate;

  /// Si existe, la descarga falla con este error.
  Object? failure;

  @override
  Stream<CatalogSnapshot> watchCatalog() => _catalog.watch();

  @override
  Future<void> refresh() async {
    refreshes++;
    await gate?.future;
    if (failure case final error?) throw error;
    _catalog.update(
      CatalogSnapshot(items: [], hasMore: false, lastUpdated: _clock()),
    );
  }

  @override
  Future<void> loadNextPage() async {}

  Future<void> dispose() => _catalog.dispose();
}
