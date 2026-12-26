import 'dart:async';
import 'dart:math';

import '../../../core/data/remote_failure.dart';
import '../../../core/data/sync_activity_tracker.dart';
import '../../../core/data/sync_log.dart';
import '../../../core/domain/pokemon_id.dart';
import '../../../core/domain/sync_failure.dart';
import '../domain/catalog_repository.dart';
import '../domain/catalog_query.dart';
import '../domain/catalog_snapshot.dart';
import '../domain/pokemon_summary.dart';
import 'catalog_image_prefetcher.dart';
import 'local/catalog_correction.dart';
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
    this.log = syncLog,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Registros por solicitud al comprobar lo descargado: 1 025 Pokémon caben
  /// en 11 solicitudes de unos 50 KB.
  static const verificationBatch = 100;

  final PokeApiCatalogSource remote;
  final CatalogLocalStore local;
  final SyncActivityTracker? activity;
  final CatalogImagePrefetcher? images;

  /// Avisa de cada fallo ya traducido; se usa para volver a comprobar la
  /// disponibilidad del servicio.
  final void Function(SyncFailure failure)? onFailure;

  /// Deja constancia de cada dato restaurado (evidencia de PA-16).
  final void Function(String message) log;
  final DateTime Function() _now;
  Future<void> _pending = Future.value();

  @override
  Stream<CatalogSnapshot> watchCatalog([
    CatalogQuery query = const CatalogQuery(),
  ]) => local.watchCatalog(query);

  @override
  Stream<PokemonSummary?> watchPokemon(PokemonId id) => local.watchPokemon(id);

  @override
  Future<void> refresh() => _enqueue(() => _guard(_verifyCatalog));

  @override
  Future<void> loadNextPage() => _enqueue(() async {
    final offset = await local.readNextOffset();
    if (offset != null) await _guard(() => _downloadPage(offset));
  });

  @override
  Future<void> loadRemaining() => _enqueue(
    () => _guard(() async {
      var offset = await local.readNextOffset();
      while (offset != null) {
        final page = await remote.fetchPage(
          offset: offset,
          pageSize: verificationBatch,
        );
        _report(
          await local.upsertPage(
            items: page.items,
            nextOffset: page.nextOffset,
            updatedAt: _now().toUtc(),
          ),
        );
        // Solo sprites (~1 KB cada uno): el arte de 1 025 Pokémon pesa más de
        // 100 MB y se guarda al verse cada uno.
        _prefetchImages(page.items.map((p) => p.spriteUrl));
        offset = page.nextOffset;
      }
    }),
  );

  /// No pasa por la cola: escribe un solo registro en su propia transacción y
  /// no usa el desplazamiento, así que no espera a una descarga larga.
  @override
  Future<void> refreshPokemon(PokemonId id) =>
      _guard(recordFailure: false, () async {
        final pokemon = await remote.fetchPokemon(id);
        if (pokemon == null) return;
        _report(
          await local.reconcile(items: [pokemon], updatedAt: _now().toUtc()),
        );
      });

  Future<void> _downloadPage(int offset) async {
    final page = await remote.fetchPage(offset: offset);
    // Una sola transacción: si algo falla aquí no queda nada a medias.
    _report(
      await local.upsertPage(
        items: page.items,
        nextOffset: page.nextOffset,
        updatedAt: _now().toUtc(),
      ),
    );
    _prefetchImages(page.items.map((p) => p.artworkUrl ?? p.spriteUrl));
  }

  /// Recorre por lotes todo lo descargado y restaura lo que difiera de PokéAPI
  /// (OF-19). El desplazamiento no retrocede y la fecha solo avanza si se
  /// comprobó todo: una interrupción obliga a repetir la comprobación.
  Future<void> _verifyCatalog() async {
    if (!await local.hasSynced()) return _downloadPage(0);

    // Null: el catálogo está completo y se recorre hasta el final.
    final downloaded = await local.readNextOffset();
    var offset = 0;
    int? next;
    do {
      final size = downloaded == null
          ? verificationBatch
          : min(verificationBatch, downloaded - offset);
      final page = await remote.fetchPage(offset: offset, pageSize: size);
      _report(
        await local.reconcile(items: page.items, updatedAt: _now().toUtc()),
      );
      if (offset == 0) {
        _prefetchImages(
          page.items.take(20).map((p) => p.artworkUrl ?? p.spriteUrl),
        );
      }
      offset += size;
      next = page.nextOffset;
    } while (next != null && (downloaded == null || offset < downloaded));

    await local.completeSync(nextOffset: next, updatedAt: _now().toUtc());
  }

  void _report(List<CatalogCorrection> corrections) {
    for (final correction in corrections) {
      log('Dato restaurado desde PokéAPI: $correction');
    }
  }

  /// Traduce el fallo, lo registra y lo propaga ya traducido.
  Future<void> _guard(
    Future<void> Function() operation, {
    bool recordFailure = true,
  }) {
    Future<void> run() async {
      try {
        await operation();
      } catch (error, stackTrace) {
        final failure = toSyncFailure(error);
        if (recordFailure) await _recordFailure(failure.kind);
        onFailure?.call(failure);
        Error.throwWithStackTrace(failure, stackTrace);
      }
    }

    return activity?.track(run) ?? run();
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
