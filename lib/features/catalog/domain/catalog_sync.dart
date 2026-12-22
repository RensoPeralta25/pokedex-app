import '../../../core/domain/pokemon_id.dart';
import 'catalog_sync_trigger.dart';

/// Contrato para pedir que el catálogo se sincronice.
///
/// La presentación depende de esta abstracción y no de la clase que decide
/// cuándo descargar, igual que depende de `CatalogRepository` y no de Drift o
/// GraphQL. Quien la implementa resuelve vigencia, conectividad y solicitudes
/// simultáneas; quien la usa solo informa el motivo.
abstract interface class CatalogSync {
  /// Sincroniza si el motivo lo amerita y termina cuando la descarga termina.
  /// Un fallo se comunica por el Future y no invalida la vista local.
  Future<void> request(CatalogSyncTrigger trigger);

  /// Igual que [request], pero no propaga el fallo. Para los disparadores que
  /// no tienen a quién reportarlo: el indicador global ya muestra el estado.
  Future<void> requestQuietly(CatalogSyncTrigger trigger);

  /// Comprueba un Pokémon contra PokéAPI al abrir su detalle (OF-20) y restaura
  /// los datos del catálogo que difieran. No propaga fallos: sin servicio se
  /// siguen mostrando los datos locales.
  Future<void> verifyPokemon(PokemonId id);
}
