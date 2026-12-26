import 'dart:async';

import '../../../core/data/remote_failure.dart';
import '../../../core/data/sync_activity_tracker.dart';
import '../../../core/domain/sync_failure.dart';
import '../domain/catalog_repository.dart';
import '../domain/catalog_snapshot.dart';
import 'catalog_image_prefetcher.dart';
import 'local/catalog_local_store.dart';
import 'remote/poke_api_catalog_source.dart';

/// Consulta PokéAPI y publica el catálogo exclusivamente desde la fuente local.
///
/// Los fallos llegan al solicitante como [SyncFailure], nunca como excepciones
/// de red o de la base, y quedan registrados en `sync_metadata.status`.
final class ObservableCatalogRepository implements CatalogRepository {
  ObservableCatalogRepository({
    required this.remote,
    required this.local,
    this.activity,
    this.images,
    this.onFailure,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final PokeApiCatalogSource remote;
  final CatalogLocalStore local;
  final SyncActivityTracker? activity;
  final CatalogImagePrefetcher? images;

  /// Avisa de cada fallo ya traducido; se usa para volver a comprobar la
  /// disponibilidad del servicio.
  final void Function(SyncFailure failure)? onFailure;
  final DateTime Function() _now;
  Future<void> _pending = Future.value();

  @override
  Stream<CatalogSnapshot> watchCatalog() => local.watchCatalog();

  @override
  Future<void> refresh() => _enqueue(() => _downloadAndStore(0));

  @override
  Future<void> loadNextPage() => _enqueue(() async {
    final offset = await local.readNextOffset();
    if (offset != null) await _downloadAndStore(offset);
  });

  Future<void> _downloadAndStore(int offset) {
    Future<void> download() async {
      try {
        final page = await remote.fetchPage(offset: offset);
        // Una sola transacción: si algo falla aquí no queda nada a medias.
        await local.upsertPage(
          items: page.items,
          nextOffset: page.nextOffset,
          updatedAt: _now().toUtc(),
        );
        _prefetchImages(page.items.map((p) => p.artworkUrl ?? p.spriteUrl));
      } catch (error, stackTrace) {
        final failure = toSyncFailure(error);
        await _recordFailure(failure.kind);
        onFailure?.call(failure);
        Error.throwWithStackTrace(failure, stackTrace);
      }
    }

    return activity?.track(download) ?? download();
  }

  /// Registro de mejor esfuerzo: si la base tampoco responde, el fallo
  /// original sigue siendo el que importa al solicitante.
  Future<void> _recordFailure(SyncFailureKind kind) async {
    try {
      await local.recordSyncFailure(kind);
    } catch (_) {
      // Se ignora a propósito; ver comentario del método.
    }
  }

  /// En segundo plano: no bloquea ni hace fallar la sincronización.
  void _prefetchImages(Iterable<Uri?> urls) {
    final prefetcher = images;
    if (prefetcher == null) return;
    unawaited(prefetcher.prefetch(urls.nonNulls).catchError((Object _) {}));
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _pending.then((_) => operation());
    // El fallo llega al solicitante y la cola queda disponible para reintentos.
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
