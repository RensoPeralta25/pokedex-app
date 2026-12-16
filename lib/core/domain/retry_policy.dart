/// Backoff exponencial con un máximo de intentos (RNF-RES-02, PS-10).
///
/// Con los valores por defecto un ciclo tiene 4 intentos: el original y tres
/// reintentos a los 2, 4 y 8 segundos.
final class RetryPolicy {
  const RetryPolicy({
    this.maxAttempts = 4,
    this.initialDelay = const Duration(seconds: 2),
    this.multiplier = 2,
    this.maxDelay = const Duration(seconds: 30),
  }) : assert(maxAttempts >= 1),
       assert(multiplier >= 1);

  /// Intentos por ciclo, contando el primero.
  final int maxAttempts;

  /// Espera antes del primer reintento.
  final Duration initialDelay;

  /// Factor por el que crece la espera en cada reintento.
  final int multiplier;

  /// Tope de la espera calculada.
  final Duration maxDelay;

  /// Espera antes del intento número [attempt] (el 2 es el primer reintento).
  ///
  /// Devuelve null si ese intento supera [maxAttempts]. Si el servicio pidió
  /// esperar más ([retryAfter]), se respeta esa espera.
  Duration? delayBefore(int attempt, {Duration? retryAfter}) {
    if (attempt < 2 || attempt > maxAttempts) return null;

    var delay = initialDelay;
    for (var retry = 2; retry < attempt && delay < maxDelay; retry++) {
      delay *= multiplier;
    }
    if (delay > maxDelay) delay = maxDelay;
    if (retryAfter != null && retryAfter > delay) delay = retryAfter;
    return delay;
  }
}
