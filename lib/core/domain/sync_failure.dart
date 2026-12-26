/// Tipos de fallo de una sincronización, independientes de la librería que
/// los produjo (RNF-RES-05, RNF-CAL-03). La capa data traduce cada excepción
/// de infraestructura a uno de estos valores.
enum SyncFailureKind {
  /// El dispositivo no tiene Internet: no se reintenta con espera, se reanuda
  /// al reconectar.
  noConnection,

  /// La petición superó el límite de tiempo (RNF-RES-01).
  timeout,

  /// Hay red, pero el servicio no responde bien: HTTP 5xx, conexión rechazada
  /// o cortada a mitad de la respuesta.
  serviceUnavailable,

  /// El servicio pidió bajar el ritmo (HTTP 429).
  rateLimited,

  /// GraphQL rechazó la consulta y no devolvió datos.
  graphql,

  /// GraphQL devolvió datos junto con errores: se descartan completos.
  partialResponse,

  /// La respuesta no tiene la forma esperada.
  invalidResponse,

  /// Cualquier otro fallo, incluido el de la base local.
  unexpected;

  /// Fallos transitorios: reintentar más tarde puede resolverlos.
  bool get isRetryable =>
      this == timeout ||
      this == serviceUnavailable ||
      this == rateLimited ||
      this == partialResponse;
}

/// Fallo de sincronización que llega a la presentación y al coordinador.
final class SyncFailure implements Exception {
  const SyncFailure(this.kind, {this.message, this.retryAfter, this.cause});

  final SyncFailureKind kind;

  /// Detalle técnico para el registro; no se muestra tal cual al usuario.
  final String? message;

  /// Espera mínima que pidió el servicio (cabecera `Retry-After`).
  final Duration? retryAfter;

  /// Excepción original, para depurar.
  final Object? cause;

  bool get isRetryable => kind.isRetryable;

  @override
  String toString() =>
      'SyncFailure(${kind.name}${message == null ? '' : ': $message'})';
}
