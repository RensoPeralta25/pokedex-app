/// Motivo por el que se solicita sincronizar el catálogo.
///
/// El coordinador decide con este valor si la solicitud procede; la operación
/// que se ejecuta es siempre la misma.
enum CatalogSyncTrigger {
  /// Arranque de la aplicación o primera vez que se observa el catálogo.
  appStart,

  /// El servicio volvió a estar disponible tras una interrupción.
  reconnect,

  /// Revisión periódica mientras la aplicación está en primer plano.
  periodic,

  /// La aplicación volvió del segundo plano. El temporizador periódico no
  /// avanza mientras el sistema la suspende, así que al reanudar se revisa.
  appResumed,

  /// El usuario pidió la actualización de forma explícita.
  manual;

  /// Todos comprueban los datos aunque estén vigentes (OF-20), salvo volver
  /// del segundo plano: cambiar de aplicación un momento no genera tráfico.
  bool get ignoresStaleness => this != CatalogSyncTrigger.appResumed;
}
