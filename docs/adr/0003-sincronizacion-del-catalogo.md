# ADR-0003 — Coordinar la sincronización del catálogo en un solo lugar

- **Estado:** aceptada; [ADR-0005](0005-restauracion-del-catalogo.md) cambió qué
  disparadores respetan la vigencia y sustituyó `detailOpened`
- **Fecha:** 24/11/2026 · revisada 16/12/2026
- **Ticket:** KAN-17 / PKD-11
- **Requisitos:** OF-11 a OF-14, OF-20; PS-02 a PS-04; RNF-RES-03

## Contexto

El catálogo ya se descarga y se guarda: `PokeApiCatalogSource` consulta
PokéAPI, `DriftCatalogLocalStore.upsertPage` escribe en una transacción y
`ObservableCatalogRepository.refresh()` une ambos pasos. Lo que faltaba no era
el *cómo* sino el *cuándo*.

Hasta ahora esa decisión vivía dentro de `_CatalogPageState`: el primer
snapshot programaba un `refresh()` y la suscripción a conectividad disparaba
otro al reconectar. Eso tiene tres problemas:

- solo funciona mientras `CatalogPage` esté construida, así que no cubre la
  revisión periódica ni la apertura del detalle (OF-11);
- la política de sincronización queda en la capa de presentación, donde no se
  puede reutilizar ni razonar sobre ella;
- `_enqueue` del repositorio **encola** las solicitudes en vez de unirlas: si
  el arranque, la reconexión y el temporizador coinciden, se ejecutan tres
  descargas seguidas del mismo recurso (incumple PS-04).

## Alternativas consideradas

| Opción | A favor | En contra |
|---|---|---|
| Un `refreshCatalog()` nuevo en el repositorio | Directo | Duplica `refresh()`; mete GraphQL en el repositorio y rompe `DemoCatalogRepository` y los tests de contrato |
| Un caso de uso que consulte la conexión antes de sincronizar | Explícito | Exige un `hasConnection()` que `ConnectivityService` no tiene; una comprobación previa agrega latencia y puede quedar desactualizada en el instante siguiente |
| Dejar los disparadores en `CatalogPage` y agregar un temporizador | Cambio mínimo | Mantiene la política en presentación y muere con la pantalla |
| **Un coordinador sobre los contratos existentes** | Una sola fuente de la política; se prueba con dobles; no toca la descarga ni la escritura | Un objeto más con ciclo de vida que alguien debe arrancar y liberar |

## Decisión

[`CatalogSyncCoordinator`](../../lib/features/catalog/data/catalog_sync_coordinator.dart)
decide cuándo sincronizar y delega en `CatalogRepository.refresh()`. Recibe el
repositorio y `ConnectivityService` por constructor; no conoce la red ni la
base de datos.

La presentación no depende de esa clase sino del contrato de dominio
[`CatalogSync`](../../lib/features/catalog/domain/catalog_sync.dart)
(`request` y `requestQuietly`). `CatalogPage` solo informa el **motivo** de
cada pedido; la decisión de descargar es del coordinador. En las pruebas, la
pantalla recibe un doble que registra los motivos.

### Disparadores

| Disparador | Cuándo | Respeta la vigencia | Requiere servicio |
|---|---|---|---|
| `appStart` | `start()` en `main()` y al montarse el catálogo | sí | no se intenta sin red |
| `reconnect` | `online` después de `offline` o `serviceUnavailable` | **no** | sí, por definición |
| `periodic` | cada **15 min** con la app en primer plano | sí | solo con `online` confirmado |
| `appResumed` | la app vuelve del segundo plano (`AppLifecycleListener` en `AppShell`) | sí | no se intenta sin red |
| `detailOpened` | al abrir el detalle de un Pokémon | sí | no se intenta sin red |
| `manual` | arrastre hacia abajo o botón de reintento | **no** | se intenta siempre |

### Vigencia y frecuencia

- **Vigencia (`staleness`): 15 minutos.** Antes de agotarse, los disparadores
  que la respetan no generan tráfico. Se mide contra
  `sync_metadata.last_success_at`, que llega a la vista como
  `CatalogSnapshot.lastUpdated`, así que sobrevive al cierre de la app.
- **Frecuencia (`period`): 15 minutos.** El temporizador solo reevalúa la
  vigencia; una actualización manual intermedia posterga la siguiente.
- `manual` nunca se bloquea por falta de servicio: el gesto del usuario merece
  una respuesta, aunque sea el error. Los demás disparadores no intentan nada
  con el estado en `offline`.

### Carga inicial y descarga bajo demanda

- **Carga inicial:** una página de 20 registros (`PokeApiCatalogSource`
  solicita 21 para saber si hay más sin pedir un conteo).
- **Páginas siguientes:** bajo demanda, con «Cargar más» →
  `loadNextPage()`, que avanza el `next_offset` guardado.
- **Imágenes:** `CatalogImagePrefetcher` las precarga en segundo plano; su
  fallo no hace fallar la sincronización.
- **Detalle:** bajo demanda al abrir la ficha.

### Sin sincronizaciones duplicadas

`request()` guarda la descarga en curso en `_inFlight` antes de su primer
`await`. Una solicitud que llega mientras hay otra activa **comparte** ese
futuro en lugar de encolar trabajo nuevo: el error llega a todos los
solicitantes y la vista local anterior se conserva. La descarga se libera en un
`finally`, antes de entregar el resultado, así que un pedido que llega justo
después inicia una descarga nueva en vez de recibir la terminada. `_enqueue` del repositorio sigue serializando `refresh`
y `loadNextPage` entre sí.

### Navegación siempre disponible

Ninguna sincronización bloquea la interfaz: `AppShell` mantiene el
`IndexedStack` y el `NavigationBar` montados, `refresh()` nunca vacía la vista
anterior y el progreso se muestra como `LinearProgressIndicator` sobre datos
ya visibles.

## Consecuencias

**Positivas**
- Los cinco disparadores se leen en una tabla y en un archivo.
- Tres solicitudes simultáneas producen una descarga, no tres.
- La vigencia persiste entre ejecuciones: reabrir la app no vuelve a bajar lo
  que ya está fresco.
- `CatalogPage` conserva su camino propio cuando no recibe coordinador, así
  que sigue siendo utilizable y comprobable de forma aislada.

**Negativas / a vigilar**
- `refresh()` solo reconstruye la **primera página**. Si el usuario cargó
  cinco, la sincronización automática actualiza 20 registros y deja el resto
  con la fecha anterior. Se acepta porque los datos de PokéAPI casi no cambian;
  ampliarlo exige recorrer los offsets guardados.
- `detailOpened` sincroniza el catálogo, no el Pokémon abierto. La
  sincronización por recurso del detalle necesita su propia fila en
  `sync_metadata` y llega con PKD-15 (KAN-21).
- El temporizador se detiene cuando el sistema suspende el isolate. Lo cubre
  `appResumed`: al volver al primer plano se revisa la vigencia una vez.
- Sin reintentos con backoff: un fallo automático espera al siguiente
  disparador. El backoff (RNF-RES-02) es de PKD-12 (KAN-18).
- El coordinador abre una tercera suscripción a `watchCatalog()`
  (`CatalogPage` y `ConnectivityIndicator` ya tienen la suya); Drift reejecuta
  la consulta por suscriptor.
- `AppDependencies.dispose()` existe pero nadie lo llama: la app vive lo mismo
  que el proceso. Hace falta si en el futuro se reconstruyen las dependencias.
