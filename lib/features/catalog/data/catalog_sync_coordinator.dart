import 'dart:async';

import '../../../core/domain/connectivity_service.dart';
import '../domain/catalog_repository.dart';
import '../domain/catalog_snapshot.dart';
import '../domain/catalog_sync.dart';
import '../domain/catalog_sync_trigger.dart';

/// Decide *cuándo* se sincroniza el catálogo. No descarga ni escribe nada:
/// delega en [CatalogRepository.refresh], que ya resuelve el *cómo*.
///
/// Reúne en un solo lugar los disparadores de PKD-11: arranque, reconexión,
/// revisión periódica, regreso del segundo plano, apertura del detalle y
/// petición del usuario.
final class CatalogSyncCoordinator implements CatalogSync {
  CatalogSyncCoordinator({
    required this.repository,
    required this.connectivity,
    this.staleness = const Duration(minutes: 15),
    this.period = const Duration(minutes: 15),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final CatalogRepository repository;
  final ConnectivityService connectivity;

  /// Vigencia de los datos locales: antes de agotarse no se vuelve a pedir,
  /// salvo que el disparador la ignore ([CatalogSyncTrigger.ignoresStaleness]).
  final Duration staleness;

  /// Cada cuánto se reevalúa la vigencia mientras la aplicación está activa.
  final Duration period;

  final DateTime Function() _now;

  final _ready = Completer<void>();
  StreamSubscription<ConnectivityStatus>? _status;
  StreamSubscription<CatalogSnapshot>? _snapshots;
  Timer? _timer;
  ConnectivityStatus _current = ConnectivityStatus.unknown;
  DateTime? _lastSuccessAt;
  Future<void>? _inFlight;
  bool _started = false;
  bool _disposed = false;

  /// Activa los disparadores automáticos: arranque, reconexión y periódico.
  ///
  /// [request] funciona sin haber llamado a este método; `start` solo agrega
  /// los disparadores que nadie pide desde la interfaz.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _ensureWatching();

    ConnectivityStatus? previous;
    _status = connectivity.watchStatus().listen((status) {
      final reconnected =
          status == ConnectivityStatus.online &&
          (previous == ConnectivityStatus.offline ||
              previous == ConnectivityStatus.serviceUnavailable);
      previous = status;
      _current = status;
      if (reconnected) unawaited(requestQuietly(CatalogSyncTrigger.reconnect));
    });

    _timer = Timer.periodic(
      period,
      (_) => unawaited(requestQuietly(CatalogSyncTrigger.periodic)),
    );

    unawaited(requestQuietly(CatalogSyncTrigger.appStart));
  }

  /// Sincroniza si el disparador lo amerita y devuelve cuando termina.
  ///
  /// Las solicitudes que llegan mientras hay una descarga en curso comparten
  /// ese trabajo en lugar de encolar otro: no se duplica la sincronización del
  /// catálogo. El fallo llega a todos los solicitantes y la vista local
  /// anterior se conserva.
  @override
  Future<void> request(CatalogSyncTrigger trigger) async {
    if (_disposed) return;
    _ensureWatching();

    // La primera lectura local dice si los datos siguen vigentes.
    if (!_ready.isCompleted) await _ready.future;
    if (_disposed) return;

    // Se comprueba después del await: dos disparadores pueden coincidir.
    final pending = _inFlight;
    if (pending != null) return pending;
    if (!_shouldSync(trigger)) return;

    // La descarga queda registrada antes de su primer await, así que ninguna
    // solicitud posterior inicia otra. Se libera en el `finally`, antes de que
    // los solicitantes reciban el resultado: quien pida justo después ya no
    // comparte una descarga terminada. El error viaja al solicitante.
    late final Future<void> refresh;
    refresh = () async {
      try {
        // `Future.sync` convierte un error inmediato en un Future fallido: así
        // el `finally` corre siempre después de registrar la descarga.
        await Future<void>.sync(repository.refresh);
      } finally {
        if (identical(_inFlight, refresh)) _inFlight = null;
      }
    }();
    _inFlight = refresh;
    return refresh;
  }

  /// Variante para los disparadores automáticos, que no tienen a quién
  /// reportarle el fallo: la vista anterior sigue en pantalla y el indicador
  /// global ya comunica el estado del servicio.
  @override
  Future<void> requestQuietly(CatalogSyncTrigger trigger) =>
      request(trigger).catchError((Object _) {});

  bool _shouldSync(CatalogSyncTrigger trigger) {
    // Sin servicio no se intenta, salvo que lo pida el usuario: su gesto
    // merece una respuesta, aunque sea el error.
    if (trigger != CatalogSyncTrigger.manual &&
        _current == ConnectivityStatus.offline) {
      return false;
    }
    // El disparador periódico solo corre con el servicio confirmado.
    if (trigger == CatalogSyncTrigger.periodic &&
        _current != ConnectivityStatus.online) {
      return false;
    }
    if (trigger.ignoresStaleness) return true;

    final last = _lastSuccessAt;
    return last == null || _now().toUtc().difference(last) >= staleness;
  }

  /// La vigencia se lee de la persistencia, no de la memoria: así sobrevive al
  /// cierre de la aplicación (`sync_metadata.last_success_at`).
  void _ensureWatching() {
    if (_snapshots != null || _disposed) return;
    _snapshots = repository.watchCatalog().listen(
      (snapshot) {
        _lastSuccessAt = snapshot.lastUpdated;
        if (!_ready.isCompleted) _ready.complete();
      },
      // Sin fecha legible se asume que no hay datos vigentes.
      onError: (Object _) {
        if (!_ready.isCompleted) _ready.complete();
      },
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    if (!_ready.isCompleted) _ready.complete();
    await _status?.cancel();
    await _snapshots?.cancel();
  }
}
