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

  /// El usuario abrió el detalle de un Pokémon.
  detailOpened,

  /// El usuario pidió la actualización de forma explícita.
  manual;

  /// Tras reconectar o a pedido del usuario no se respeta la vigencia: los
  /// datos locales pueden haber quedado atrás mientras no había servicio.
  bool get ignoresStaleness =>
      this == CatalogSyncTrigger.manual || this == CatalogSyncTrigger.reconnect;
}
