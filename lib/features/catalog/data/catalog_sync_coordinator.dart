import 'dart:async';

import '../../../core/data/sync_log.dart';
import '../../../core/domain/connectivity_service.dart';
import '../../../core/domain/pokemon_id.dart';
import '../../../core/domain/retry_policy.dart';
import '../../../core/domain/sync_failure.dart';
import '../domain/catalog_repository.dart';
import '../domain/catalog_snapshot.dart';
import '../domain/catalog_sync.dart';
import '../domain/catalog_sync_trigger.dart';

/// Decide *cuándo* se sincroniza el catálogo. No descarga ni escribe nada:
/// delega en [CatalogRepository.refresh], que ya resuelve el *cómo*.
///
/// Reúne en un solo lugar los disparadores de PKD-11: arranque, reconexión,
/// revisión periódica, regreso del segundo plano y petición del usuario, más la
/// comprobación individual al abrir un detalle ([verifyPokemon]). Tras un fallo transitorio programa reintentos con
/// backoff exponencial según [retryPolicy] (PKD-12).
final class CatalogSyncCoordinator implements CatalogSync {
  CatalogSyncCoordinator({
    required this.repository,
    required this.connectivity,
    this.staleness = const Duration(minutes: 15),
    this.period = const Duration(minutes: 15),
    this.retryPolicy = const RetryPolicy(),
    DateTime Function()? now,
    void Function(String message)? log,
  }) : _now = now ?? DateTime.now,
       _log = log ?? syncLog;

  final CatalogRepository repository;
  final ConnectivityService connectivity;

  /// Vigencia de los datos locales: antes de agotarse no se vuelve a pedir,
  /// salvo que el disparador la ignore ([CatalogSyncTrigger.ignoresStaleness]).
  final Duration staleness;

  /// Cada cuánto se reevalúa la vigencia mientras la aplicación está activa.
  final Duration period;

  /// Cuántas veces y con qué espera se reintenta un fallo transitorio.
  final RetryPolicy retryPolicy;

  final DateTime Function() _now;

  /// Registro de intentos y reintentos; en depuración sale por consola
  /// (evidencia de PA-08).
  final void Function(String message) _log;

  final _ready = Completer<void>();
  StreamSubscription<ConnectivityStatus>? _status;
  StreamSubscription<CatalogSnapshot>? _snapshots;
  Timer? _timer;
  ConnectivityStatus _current = ConnectivityStatus.unknown;
  DateTime? _lastSuccessAt;
  Future<void>? _inFlight;
  Timer? _retryTimer;

  /// Intentos fallidos seguidos en el ciclo actual.
  int _failures = 0;
  bool _started = false;

  /// La comprobación del arranque se pide desde `main` y desde la pantalla.
  bool _startupChecked = false;

  /// Comprobaciones individuales en curso, para no repetirlas por recurso.
  final _verifying = <PokemonId, Future<void>>{};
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

    // El usuario y la reconexión empiezan un ciclo nuevo de inmediato; los
    // demás disparadores no adelantan un reintento ya programado.
    final startsCycle = _startsNewCycle(trigger);
    if (_retryTimer != null) {
      if (!startsCycle) return;
      _cancelRetry();
    }
    if (startsCycle) _failures = 0;
    if (!_shouldSync(trigger)) return;
    return _attempt(trigger.name);
  }

  @override
  Future<void> verifyPokemon(PokemonId id) async {
    if (_disposed || _current == ConnectivityStatus.offline) return;
    return _verifying[id] ??= _verify(id);
  }

  Future<void> _verify(PokemonId id) async {
    try {
      await repository.refreshPokemon(id);
    } on Object catch (error) {
      _log('No se pudo comprobar #$id: $error');
    } finally {
      // Sin `await`: el Future eliminado es este mismo.
      unawaited(_verifying.remove(id));
    }
  }

  static bool _startsNewCycle(CatalogSyncTrigger trigger) =>
      trigger == CatalogSyncTrigger.manual ||
      trigger == CatalogSyncTrigger.reconnect;

  /// Ejecuta un intento de descarga y, si falla, decide el reintento.
  Future<void> _attempt(String reason) {
    _log(
      'Sincronizando catálogo ($reason, '
      'intento ${_failures + 1} de ${retryPolicy.maxAttempts})',
    );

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
        _failures = 0;
        _log('Catálogo sincronizado');
      } catch (error) {
        _failures++;
        _scheduleRetry(error);
        rethrow;
      } finally {
        if (identical(_inFlight, refresh)) _inFlight = null;
      }
    }();
    _inFlight = refresh;
    return refresh;
  }

  /// Programa el siguiente intento si el fallo es transitorio y quedan
  /// intentos en el ciclo. Si no, el ciclo termina y se espera al próximo
  /// disparador (reconexión, revisión periódica o pedido del usuario).
  void _scheduleRetry(Object error) {
    if (_disposed) return;
    final failure = error is SyncFailure ? error : null;
    final kind = failure?.kind.name ?? '${error.runtimeType}';

    if (failure?.kind == SyncFailureKind.noConnection) {
      _failures = 0;
      _log('Fallo ($kind): se reanudará al recuperar la conexión');
      return;
    }
    if (failure == null || !failure.isRetryable) {
      _failures = 0;
      _log('Fallo ($kind): no es transitorio, no se reintenta');
      return;
    }

    final nextAttempt = _failures + 1;
    final delay = retryPolicy.delayBefore(
      nextAttempt,
      retryAfter: failure.retryAfter,
    );
    if (delay == null) {
      _failures = 0;
      _log(
        'Fallo ($kind): se alcanzó el límite de '
        '${retryPolicy.maxAttempts} intentos',
      );
      return;
    }
    _log(
      'Fallo ($kind): intento $nextAttempt de ${retryPolicy.maxAttempts} '
      'en ${delay.inMilliseconds} ms',
    );
    _retryTimer = Timer(delay, _retry);
  }

  void _retry() {
    _retryTimer = null;
    if (_disposed || _inFlight != null) return;
    // Sin red no tiene sentido intentar: la reconexión abrirá otro ciclo.
    if (_current == ConnectivityStatus.offline) {
      _failures = 0;
      _log('Reintento cancelado: sin conexión, se espera la reconexión');
      return;
    }
    unawaited(_attempt('reintento').catchError((Object _) {}));
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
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
    final last = _lastSuccessAt;
    final stale = last == null || _now().toUtc().difference(last) >= staleness;
    if (trigger == CatalogSyncTrigger.appStart) {
      if (_startupChecked) return stale;
      _startupChecked = true;
    }
    return stale || trigger.ignoresStaleness;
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
    _cancelRetry();
    if (!_ready.isCompleted) _ready.complete();
    await _status?.cancel();
    await _snapshots?.cancel();
  }
}
