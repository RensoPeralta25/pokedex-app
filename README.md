# Pokédex — Proyecto final de Desarrollo de Aplicaciones Móviles

Pokédex móvil en Flutter que consume la API GraphQL de
[PokéAPI](https://pokeapi.co) con una arquitectura **Offline-First +
Online-Preferred**: la interfaz siempre se construye desde una base de datos
local y, cuando el servicio está disponible, la app descarga información
actualizada, la guarda en esa base y la interfaz se entera del cambio.

Estado del **avance** (≈ 40 % del proyecto): catálogo paginado desde PokéAPI,
persistencia local con SQLite, funcionamiento sin conexión tras reiniciar,
indicador global de conectividad e imágenes disponibles sin conexión. El
detalle completo, favoritos en la interfaz, búsqueda, filtros y trivia
corresponden a la entrega final.

## Contenido

1. [Requisitos e instalación](#requisitos-e-instalación)
2. [Tecnologías y justificación](#tecnologías-y-justificación)
3. [Arquitectura](#arquitectura)
4. [Estructura del proyecto](#estructura-del-proyecto)
5. [Estrategia Offline-First](#estrategia-offline-first)
6. [GraphQL y paginación](#graphql-y-paginación)
7. [Sincronización](#sincronización)
8. [Persistencia local](#persistencia-local)
9. [Búsqueda, filtros y orden](#búsqueda-filtros-y-orden)
10. [Trivia](#trivia-quién-es-este-pokémon)
11. [Accesibilidad](#accesibilidad)
12. [Gestión de conectividad](#gestión-de-conectividad)
13. [Imágenes sin conexión](#imágenes-sin-conexión)
14. [Funcionalidades adicionales implementadas](#funcionalidades-adicionales-implementadas)
15. [Pruebas y verificación](#pruebas-y-verificación)
16. [Limitaciones conocidas](#limitaciones-conocidas)
17. [Decisiones de arquitectura (ADR)](#decisiones-de-arquitectura-adr)
18. [Uso de herramientas de IA](#uso-de-herramientas-de-ia)
19. [Historial por ticket](#historial-por-ticket)

## Requisitos e instalación

| Requisito | Versión |
|---|---|
| Flutter (stable) | 3.47 o superior, con Dart compatible con `^3.13.5` |
| Android SDK | API 24 o superior en el dispositivo |
| Android NDK | **28.2.13676358** (Drift compila SQLite nativo con el NDK) |
| Dispositivo | Teléfono Android con depuración USB o emulador |

```sh
flutter pub get
flutter run
```

- Si Gradle no instala el NDK solo: Android Studio → SDK Manager → SDK Tools →
  NDK, o `android sdk install ndk/28.2.13676358`.
- El código generado de Drift (`*.g.dart`) está versionado: no hace falta
  ejecutar `build_runner` para correr la app. Solo se regenera si cambian las
  tablas (ver [Migraciones](#migraciones)).
- APK de depuración: `flutter build apk --debug`. Para un teléfono con poco
  espacio, `flutter build apk --release --split-per-abi --target-platform android-arm64`
  genera uno de ~18 MB.

## Tecnologías y justificación

| Dependencia | Para qué | Por qué |
|---|---|---|
| Flutter / Dart | Aplicación multiplataforma | Exigido por el enunciado |
| `HttpClient` de `dart:io` | Cliente GraphQL (POST JSON) | Una sola consulta con variables no justifica un cliente GraphQL completo; la caché normalizada de esos clientes no sustituye la persistencia estructurada (§6.5) |
| [`drift`](https://pub.dev/packages/drift) ^2.35 + [`drift_flutter`](https://pub.dev/packages/drift_flutter) ^0.3 | Base local SQLite | Claves, índices y transacciones reales; consultas reactivas que solo emiten datos confirmados; migraciones con esquemas exportados; ejecución en un isolate de fondo. Ver [ADR-0001](docs/adr/0001-persistencia-drift.md) |
| [`connectivity_plus`](https://pub.dev/packages/connectivity_plus) ^7.3 | Cambios de red del dispositivo | Avisa al instante de Wi-Fi, datos o modo avión; la disponibilidad real se confirma con GraphQL. Ver [ADR-0002](docs/adr/0002-disponibilidad-graphql.md) |
| [`cached_network_image`](https://pub.dev/packages/cached_network_image) ^4.0 + [`flutter_cache_manager`](https://pub.dev/packages/flutter_cache_manager) ^3.5 | Imágenes en disco | Caché con límite de objetos y caducidad configurables; permite precargar y mostrar sin red |
| `drift_dev` ^2.35, `build_runner` ^2.17 (desarrollo) | Generación de código y migraciones de Drift | Requeridos por Drift |
| `flutter_lints` ^6.0 (desarrollo) | Análisis estático | RNF-CAL-01 |

**Gestión de estado.** Se usan `Stream`, `ValueNotifier` (tema) y
`ChangeNotifier` (partida de trivia, con sus fases explícitas en `TriviaPhase`)
con inyección por constructor, sin Riverpod ni BLoC. Cada repositorio expone un
`Stream` observable (catálogo, favoritos, conectividad, sincronización) y las
pantallas solo se suscriben. Cubre el alcance sin una dependencia más, y los
contratos permiten introducir un gestor de estado sin cambiar las capas de
datos.

## Arquitectura

Organización por funcionalidades con tres capas. Las dependencias apuntan
hacia el dominio (P-04).

| Capa | Responsabilidad | No puede |
|---|---|---|
| `presentation` | Pantallas, widgets, estados de carga/vacío/error, indicador | Acceder a GraphQL ni a la base |
| `domain` | Entidades (`PokemonId`, `PokemonSummary`, `CatalogSnapshot`), contratos de repositorio y servicios | Importar Flutter, Drift ni HTTP |
| `data` | Repositorios, fuentes remota y local, DTO, tablas, caché de imágenes | Exponer DTO o filas de Drift a la presentación |

```
 Presentation                 Domain (contratos)                Data
┌──────────────────┐   ┌──────────────────────────┐   ┌─────────────────────────────────┐
│ CatalogPage      │──►│ CatalogRepository        │◄──│ ObservableCatalogRepository      │
│ PokemonCatalogCard│  │ FavoritesRepository      │◄──│ DriftFavoritesRepository         │
│ ConnectivityIndicator►│ ConnectivityService     │◄──│ ApiConnectivityService           │
│ FavoritesPage    │   │ SyncActivityMonitor      │◄──│ SyncActivityTracker              │
└──────────────────┘   └──────────────────────────┘   │  ├─ PokeApiCatalogSource (GraphQL)│
                                                       │  ├─ DriftCatalogLocalStore (SQLite)│
                                                       │  └─ CacheImagePrefetcher (disco) │
                                                       └─────────────────────────────────┘
```

[`AppDependencies.production()`](lib/app/app_dependencies.dart) es el único
punto que crea implementaciones concretas y las entrega por constructor
(RNF-MAN-03). `AppDependencies.demo()` usa dobles en memoria para las pruebas
de widgets. Los acuerdos de contratos de KAN-7 están en
[docs/architecture.md](docs/architecture.md).

## Estructura del proyecto

```
lib/
  app/                         composición, navegación e indicador global
  core/
    domain/                    PokemonId, conectividad, fallos, reintentos, preferencias
    data/                      monitor de conectividad, traducción de errores, imágenes
    database/                  AppDatabase (Drift), migraciones, sync_metadata, preferences
    presentation/              imagen de Pokémon y colores de estado compartidos
  features/
    catalog/
      domain/                  PokemonSummary, CatalogQuery, CatalogRepository, CatalogSync
      data/
        remote/                cliente GraphQL, fuente paginada y DTO
        local/                 tablas y DriftCatalogLocalStore
                               repositorio, coordinador de sincronización, precarga
      presentation/            catálogo, buscador y filtros
    favorites/                 domain / data (Drift) / presentation
    pokemon_detail/            presentation (destino inicial)
    trivia/                    domain (reglas) / data (Drift) / presentation (es/en)
    settings/                  tema claro y oscuro
drift_schemas/                 esquemas exportados por versión
test/                          pruebas por capa (core, data/local, drift, app)
docs/                          architecture.md, defensa.md y adr/
tool/                          db_inspector.sh para la demostración
```

## Estrategia Offline-First

- **Fuente de verdad local (OF-16, OF-17).** La pantalla del catálogo solo
  observa `CatalogRepository.watchCatalog()`, que en producción es un
  `Stream` de la base SQLite. Ningún widget recibe respuestas GraphQL.
- **Recorrido de un dato.** PokéAPI → `PokeApiGraphqlClient` (POST) →
  `PokemonCatalogDto` valida y convierte a `PokemonSummary` →
  `ObservableCatalogRepository` → `DriftCatalogLocalStore.upsertPage`
  (transacción) → Drift notifica el cambio → `watchCatalog()` emite una vista
  nueva → `CatalogPage` redibuja.
- **Sin bloqueos (OF-03).** Al abrir, la pantalla muestra de inmediato lo que
  haya en la base (o el estado vacío) y, después del primer cuadro, llama a
  `refresh()` en segundo plano. Se puede navegar mientras tanto.
- **Carga inicial (PS-02).** La primera ejecución descarga solo la primera
  página (20 Pokémon). Las siguientes se piden con «Cargar más». No se
  descarga el catálogo completo de entrada.
- **Sin conexión (OF-05, OF-10).** Si `refresh()` falla, la cuadrícula se
  mantiene con los datos guardados y aparece «No se pudo actualizar el
  catálogo» con un botón para reintentar. Tras un cierre forzado sin red, la
  app abre con los mismos datos (PA-04, probado en dispositivo).
- **Errores remotos (OF-04).** Una respuesta inválida o con `errors` de
  GraphQL se rechaza antes de escribir; un fallo al guardar revierte la
  transacción y no cambia la vista.

## GraphQL y paginación

[`PokeApiCatalogSource`](lib/features/catalog/data/remote/poke_api_catalog_source.dart)
consulta `https://graphql.pokeapi.co/v1beta2` pidiendo solo los campos del
catálogo: ID del recurso, número nacional (`pokemon_species_id`), nombre, tipos
ordenados por ranura y las direcciones del arte oficial y del sprite frontal
(`sprites(path: …)`, sin traer el JSON completo: 52 KB en vez de 2.5 MB por
cada 100 Pokémon). Filtra
`is_default` para mostrar la variedad predeterminada de cada especie y ordena
por número nacional e ID.

**Paginación por desplazamiento (RF-CAT-02).** PokéAPI admite `limit` y
`offset`, y el orden fijo los hace estables:

1. Cada página pide **21** registros para mostrar **20**.
2. Si llegan 21, devuelve 20 y `nextOffset = offset + 20`; si llegan 20 o
   menos, `nextOffset = null` (fin del catálogo).
3. El desplazamiento se guarda en `sync_metadata` **en la misma transacción**
   que los Pokémon, así que solo avanza si la página se guardó.

**Errores.** [`PokeApiGraphqlClient`](lib/features/catalog/data/remote/poke_api_graphql_client.dart)
limita la petición completa a **15 s** y cierra la conexión al terminar.
Rechaza HTTP distinto de 200, JSON inválido y respuestas con `errors`, aunque
traigan datos parciales. Cada fallo se traduce a un tipo de dominio
(`noConnection`, `timeout`, `serviceUnavailable`, `rateLimited`, `graphql`,
`partialResponse`, `invalidResponse`) que decide si se reintenta; ver
[Sincronización](#sincronización) y
[ADR-0004](docs/adr/0004-errores-y-reintentos.md).

## Sincronización

[`CatalogSyncCoordinator`](lib/features/catalog/data/catalog_sync_coordinator.dart)
decide **cuándo** se actualiza el catálogo; `refresh()` del repositorio resuelve
**cómo**. La pantalla pide la actualización a través del contrato de dominio
`CatalogSync` e indica solo el motivo. Detalle y alternativas en
[ADR-0003](docs/adr/0003-sincronizacion-del-catalogo.md).

| Evento | Motivo | ¿Descarga? |
|---|---|---|
| Arrancar la aplicación | `appStart` | Siempre, una vez por arranque |
| Pasar de «Sin conexión» o «Servicio no disponible» a «En línea» | `reconnect` | Siempre (PA-07); también reintenta imágenes |
| Cada 15 min con la app en primer plano | `periodic` | Solo con el servicio en línea |
| Volver del segundo plano | `appResumed` | Si los datos tienen 15 min o más |
| Abrir el detalle de un Pokémon | `verifyPokemon(id)` | Solo ese Pokémon, siempre; sin bloquear la navegación |
| Arrastrar el catálogo hacia abajo, «Reintentar» / «Reintentar actualización» | `manual` | Siempre, incluso sin conexión (el usuario ve el error) |
| «Cargar más» | — | `loadNextPage()`: descarga la página indicada por `next_offset` |

- **Restauración remoto → local (OF-19 a OF-21, PS-12).** Cada comprobación
  recorre en lotes de 100 todo lo descargado, compara campo por campo con
  PokéAPI y escribe solo lo que falta o difiere. La consola registra
  `[sync] Dato restaurado desde PokéAPI: #25 (nombre: X → pikachu)`. Favoritos y
  demás datos del usuario no se tocan. Ver
  [ADR-0005](docs/adr/0005-restauracion-del-catalogo.md).
- **Vigencia (PS-03): 15 minutos**, medida contra
  `sync_metadata.last_success_at`, así que se conserva al cerrar la app.
- **Carga inicial y bajo demanda (PS-02):** la primera ejecución descarga una
  página de 20 Pokémon; las siguientes llegan con «Cargar más» o «Descargar
  todo» y las imágenes se
  precargan en segundo plano.
- **Sin sincronizaciones duplicadas por recurso (RNF-RES-03).** Las peticiones
  que coinciden con una descarga en curso la comparten en lugar de iniciar otra.
- **Reintentos con backoff (RNF-RES-02, OF-15).** Un fallo transitorio
  (timeout, HTTP 5xx, HTTP 429, respuesta parcial) se reintenta hasta **4
  intentos** con esperas de **2, 4 y 8 s** (o el `Retry-After` del servicio).
  Sin conexión no se reintenta: se reanuda al reconectar. «Reintentar» y la
  reconexión no esperan el backoff. Cada intento se registra en consola con el
  prefijo `[sync]`.
- **Interrupciones (PS-07).** La página se guarda completa o no se guarda; la
  operación interrumpida se **reinicia** (página 1 o el `next_offset`
  guardado) sin duplicar registros.
- **Estado de error persistido (PS-10).** `sync_metadata.status` guarda
  `success` o `failed:<tipo>` sin tocar la fecha ni el desplazamiento.

- **Sin solicitudes concurrentes (RNF-RES-03).** `ObservableCatalogRepository`
  serializa `refresh()` y `loadNextPage()` en una cola: cada operación lee el
  desplazamiento que dejó la anterior.
- **Sin duplicados (PS-06, PA-13).** Upsert por `PokemonId`; los tipos de cada
  Pokémon recibido se reemplazan. Tres guardados de la misma página dejan los
  mismos conteos (prueba automática).
- **Transacciones (RNF-RES-04).** Pokémon, tipos y metadatos se confirman
  juntos o no se confirma nada.
- **Actividad visible.** Cada descarga se registra en `SyncActivityTracker`; el
  indicador muestra «Sincronizando…» mientras dura.
- **Registro de última sincronización (PS-09).** `sync_metadata.last_success_at`
  llega al indicador como hora de la última actualización.

## Persistencia local

Base SQLite con Drift en el archivo `pokedex.sqlite` del directorio de la app.

### Modelo de datos (PS-01)

```
pokemon ─────────────< pokemon_types >──────────── types
id PK                  pokemon_id FK (cascade)      name PK
name                   slot
national_number        type_name FK                 
artwork_url            PK (pokemon_id, slot)
sprite_url
generation
base_stat_total
updated_at (UTC)

favorites                          sync_metadata
pokemon_id PK (sin FK)             resource_key PK ('catalog')
created_at (UTC)                   last_success_at (UTC)
                                   next_offset (>= 0 o NULL)
preferences                        status
key PK
value                              trivia_results ───< trivia_answers
                                   id PK               trivia_result_id FK (cascade)
trivia_achievements                score               position
key PK                             correct_answers     pokemon_id (sin FK)
unlocked_at (UTC)                  total_questions     selected_id
                                   best_streak         correct
                                   played_at (UTC)     PK (trivia_result_id, position)
```

| Tabla | Para qué | Archivo |
|---|---|---|
| `pokemon` | Un registro por Pokémon del catálogo | [catalog_tables.dart](lib/features/catalog/data/local/catalog_tables.dart) |
| `types` | Tipos conocidos (clave natural: nombre) | mismo archivo |
| `pokemon_types` | Relación Pokémon–tipo; `slot` conserva el orden de PokéAPI | mismo archivo |
| `favorites` | Favoritos del usuario | [favorites_table.dart](lib/features/favorites/data/local/favorites_table.dart) |
| `preferences` | Preferencias del usuario por clave | [preferences_table.dart](lib/core/database/preferences_table.dart) |
| `trivia_results`, `trivia_answers` | Partidas terminadas y sus respuestas | [trivia_tables.dart](lib/features/trivia/data/local/trivia_tables.dart) |
| `trivia_achievements` | Logros conseguidos y su fecha | mismo archivo |
| `sync_metadata` | Última actualización exitosa y siguiente página por recurso | [sync_metadata_table.dart](lib/core/database/sync_metadata_table.dart) |

**Índices (RNF-REN-02)**

| Índice | Columnas | Uso |
|---|---|---|
| `idx_pokemon_order` | `pokemon(national_number, id)` | Orden del catálogo |
| `idx_pokemon_name` | `pokemon(name)` | Orden por nombre (RF-FIL-03) |
| `idx_pokemon_types_type` | `pokemon_types(type_name)` | Filtro por tipo (RF-FIL-01) |
| `idx_pokemon_generation` | `pokemon(generation, national_number, id)` | Filtro por generación, ya en orden de número (RF-FIL-01) |
| `idx_pokemon_stat_total` | `pokemon(base_stat_total)` | Orden por total de estadísticas (RF-FIL-03) |
| `idx_trivia_results_score` | `trivia_results(score, played_at)` | Ranking de la trivia (RF-TRV-03) |

Una prueba comprueba con `EXPLAIN QUERY PLAN` que cada consulta usa su índice.
La búsqueda es por parte del nombre (`LIKE '%texto%'`), que no puede usar un
índice: recorre la tabla. Con los 1 025 Pokémon reales tarda menos de 50 ms.

**Decisiones**

- **Claves estables (PS-05).** `pokemon.id` es el ID del recurso de PokéAPI
  (`PokemonId`); el número nacional se guarda aparte. Restricciones `CHECK`
  impiden IDs, `slot` y desplazamientos negativos.
- **Datos del usuario separados (PS-11).** `favorites.pokemon_id` no tiene
  clave foránea: ninguna operación del catálogo puede borrar o modificar
  favoritos. [`DriftFavoritesRepository`](lib/features/favorites/data/local/drift_favorites_repository.dart)
  es idempotente (repetir `true` conserva la fecha original).
- **Lectura consistente.** Cada vista del catálogo se lee dentro de una
  transacción para que Pokémon, tipos y metadatos correspondan al mismo estado.
- **Fechas** como texto ISO-8601 en UTC (`build.yaml`).
- **Rendimiento (RNF-REN-03).** `drift_flutter` ejecuta SQLite en un isolate de
  fondo.

### Migraciones

| Versión | Cambio |
|---|---|
| 1 | Catálogo, favoritos y metadatos |
| 2 | `generation`, `base_stat_total` y sus índices (KAN-28) |
| 3 | `preferences` (KAN-29) |
| 4 | `trivia_results`, `trivia_answers`, `trivia_achievements` (KAN-32) |

Las pruebas migran desde cada versión anterior y comprueban que una base v1 con
datos los conserva. Cada versión publicada se exporta a
[`drift_schemas/`](drift_schemas/app_database/) y una prueba valida que la base
coincide con ese esquema (PS-10). Para cambiar las tablas:

1. Modificar la tabla y subir `schemaVersion`.
2. `dart run build_runner build`.
3. `dart run drift_dev make-migrations` (exporta el esquema y genera los pasos
   y sus pruebas).
4. Escribir el paso en `migration.onUpgrade` y ejecutar `flutter test test/drift`.

### Revisar la base en un dispositivo

Con la versión debug:

```sh
tool/db_inspector.sh count              # registros por tabla (PA-13)
tool/db_inspector.sh show 25            # un Pokémon y los metadatos
tool/db_inspector.sh alter 25 HACKEADO  # altera nombre y tipo (PA-16)
```

Requiere `adb` y `sqlite3` en la computadora. El inspector de Android Studio no
sirve: solo ve el SQLite de Android y Drift usa el suyo.

## Búsqueda, filtros y orden

| Función | Cómo |
|---|---|
| Búsqueda por nombre (RF-CAT-03) | Parte del nombre, con espera de 400 ms tras la última tecla |
| Filtros (RF-FIL-01) | Hasta dos tipos (se exigen ambos) y una generación, con su región |
| Orden (RF-FIL-03) | Número, nombre o total de estadísticas base, en ambos sentidos |
| Catálogo parcial (RF-FIL-05) | Aviso con la cantidad descargada y botón «Descargar todo» |

`CatalogQuery` (dominio) describe la consulta y `DriftCatalogLocalStore` la
resuelve en SQLite, así que todo se combina y funciona sin conexión.
«Descargar todo» trae los datos en lotes de 100 (unos 7 s en la prueba) y
precarga solo los sprites: el arte de todos pesa más de 100 MB. Si se
interrumpe, continúa donde quedó.

**Entre sesiones (RF-FIL-04).** Cada cambio se guarda en `preferences`
(`catalog_query`) y se restaura al abrir, incluso sin conexión. «Restablecer»
vuelve a la vista inicial. Si la preferencia no se puede leer, se usa la
inicial. La sincronización no escribe en esta tabla.

## Trivia «¿Quién es este Pokémon?»

| Regla | Valor |
|---|---|
| Preguntas por partida | 10, sin repetir Pokémon |
| Opciones | 4 nombres, uno correcto |
| Tiempo | 15 s por pregunta; al agotarse cuenta como fallo |
| Puntuación | 100 por acierto + 5 por cada segundo completo restante (máximo 175); un fallo no resta |
| Mínimo para jugar (RF-TRV-05) | 10 Pokémon con imagen guardada en el dispositivo |

Las reglas están en [`TriviaRules`](lib/features/trivia/domain/trivia_rules.dart)
y [`TriviaGame`](lib/features/trivia/domain/trivia_game.dart), sin widgets, reloj
ni red. [`LocalTriviaSource`](lib/features/trivia/data/local_trivia_source.dart)
elige al azar entre los Pokémon cuya imagen ya está en la caché, así que una
partida nunca necesita Internet. La carga inicial (20 Pokémon con su arte) basta
para jugar.

- **Idiomas (RF-TRV-06).** Todos los textos están en
  [`TriviaStrings`](lib/features/trivia/presentation/trivia_strings.dart) en
  español e inglés; un texto sin traducir no compila. El idioma se cambia desde
  la barra superior y se recuerda.
- **Tiempo.** Se detiene al cambiar de pestaña o salir de la app y sigue al
  volver. Un segundo toque o un toque tardío no cambia la respuesta.
- **Datos insuficientes.** Explica cuántos Pokémon faltan y lleva al catálogo.
- **Ranking (RF-TRV-03).** Las 10 mejores partidas. Cada partida se guarda al
  responder la última pregunta, con sus respuestas y logros en una transacción.
- **Logros (RF-TRV-04).** Uno conseguido no se pierde:

| Logro | Umbral |
|---|---|
| Primer encuentro | Terminar 1 partida |
| En racha | 5 aciertos seguidos en una partida |
| Entrenador veloz | 1 000 puntos en una partida |
| Vista perfecta | Una partida sin fallos |
| Veterano | 10 partidas |
| Profesor Pokémon | 50 aciertos en total |

## Accesibilidad

| Requisito | Cómo se cumple |
|---|---|
| Etiquetas (RNF-ACC-01) | Cada tarjeta es un solo botón con número, nombre y tipos; la silueta de la trivia no revela el nombre; los indicadores de carga dicen qué cargan |
| Contraste (RNF-ACC-02) | 4.5:1 en texto con ambos temas |
| Objetivos táctiles (RNF-ACC-03) | 48 × 48 dp como mínimo |
| Texto al 200 % (RNF-ACC-04) | Sin desbordes en 360 × 640; avisos y botones del catálogo se desplazan con la lista |
| Sin depender del color (RNF-ACC-05) | Icono y texto en el indicador, las respuestas de la trivia y los logros |

[accessibility_test.dart](test/accessibility/accessibility_test.dart) recorre
todas las pantallas con los dos temas y aplica las guías de Flutter
(`textContrastGuideline`, `androidTapTargetGuideline`,
`labeledTapTargetGuideline`), y repite el recorrido con texto al 200 %. Al
integrar el detalle y los favoritos hay que agregarlos a ese recorrido. Falta
comprobarlo con TalkBack en el teléfono.

## Gestión de conectividad

Una barra fija arriba de todas las pantallas (catálogo, favoritos, trivia y
detalle) combina disponibilidad del servicio, actividad de sincronización y
vigencia de los datos (IND-01 a IND-07).

| Estado | Cuándo | Indicador |
|---|---|---|
| Verificando | Al iniciar, antes de la primera comprobación | «Verificando conexión…» |
| En línea | PokéAPI respondió una consulta GraphQL | «En línea» |
| Sincronizando | En línea y hay una descarga en curso | «Sincronizando…» con progreso |
| Sin conexión | No hay red o no se resuelve el servidor | «Sin conexión» |
| Servicio no disponible | Hay red, pero la API falla, tarda más de 5 s o devuelve errores | «Servicio no disponible» |

- **Disponibilidad real (IND-02).**
  [`ApiConnectivityService`](lib/core/data/api_connectivity_service.dart)
  escucha `connectivity_plus` y, con red, envía `query { __typename }` a
  PokéAPI con límite de 5 s, repetida cada 30 s. Solo una respuesta válida
  produce «En línea».
- **Sin parpadeos (IND-06).** Perder «En línea» exige dos fallos seguidos (el
  segundo a los 3 s); recuperarlo es inmediato. «Sincronizando…» dura al menos
  800 ms aunque la descarga termine antes.
- **Simular la API caída con red activa (PA-08, PA-12).** La descarga y la
  comprobación usan la misma dirección, que se cambia al compilar:

  ```sh
  flutter run --dart-define=POKEAPI_ENDPOINT=http://127.0.0.1:9
  ```
- **Dimensiones separadas (§7.4).** `ConnectivityStatus` y `SyncActivity` son
  contratos distintos; «Sincronizando» solo aparece con el servicio en línea.
- **Procedencia y vigencia (IND-04).** La segunda línea no repite el estado de
  conexión: «Datos de PokéAPI · actualizados: HH:mm» si hay servicio y la última
  descarga tiene menos de 15 min; «Datos guardados · última actualización:
  HH:mm» en cualquier otro caso. Al reconectar puede decir «En línea» y seguir
  mostrando datos guardados hasta que termine la descarga.
- **Reacción a descargas fallidas.** Un fallo al descargar adelanta la
  comprobación de salud (`recheck()`), sin esperar el sondeo de 30 s.
- **Accesibilidad (IND-05).** Icono, texto y color, y una etiqueta `Semantics`
  con región en vivo que TalkBack anuncia. El indicador se pinta después de
  las rutas del `Navigator` para que su `BlockSemantics` no lo oculte.

Detalle de la decisión en [ADR-0002](docs/adr/0002-disponibilidad-graphql.md).

## Imágenes sin conexión

| Decisión (PS-08) | Valor |
|---|---|
| Qué se guarda | El arte oficial de cada Pokémon guardado (o su sprite si no tiene arte) |
| Cuándo | Al guardar cada página, en segundo plano ([`CacheImagePrefetcher`](lib/features/catalog/data/catalog_image_prefetcher.dart), hasta 4 descargas a la vez); también al mostrarse una imagen nueva |
| Dónde | Carpeta de caché de la app (`pokedex_images`), con el índice de `flutter_cache_manager` |
| Límite | 1 200 imágenes ([`PokedexImageCache`](lib/core/data/pokedex_image_cache.dart)) |
| Limpieza | Al pasar el límite se borran las menos usadas; las que no se usan en 365 días caducan |
| Respaldo (OF-08) | Arte oficial → sprite → icono de Pokébola |
| Memoria (RNF-REN-04) | Cada imagen se decodifica al ancho real de la tarjeta (`memCacheWidth`) |

La precarga no forma parte de la transacción ni del estado «Sincronizando»: si
falla, la sincronización termina igual. Al volver la conexión se reintentan
las imágenes que habían fallado. En el dispositivo de prueba, 40 Pokémon
ocuparon ~6 MB y se vieron sin conexión tras un cierre forzado (PA-10).

## Funcionalidades adicionales implementadas

Recomendadas u opcionales en el enunciado, o adicionales:

- Indicador con los cuatro estados de la entrega final («Servicio no
  disponible» y «Sincronizando», no solo Online/Offline) y la hora de la
  última actualización.
- Actualización automática del catálogo al recuperar la conexión (PA-07).
- Precarga de imágenes para verlas sin conexión aunque nunca se hayan mostrado.
- Temas claro y oscuro (RF-COM-06): siguen al sistema o se eligen desde el
  catálogo, y la elección se conserva. Los colores de estado (indicador y
  trivia) tienen versión para cada tema.
- Filtro por generación con su región (RF-FIL-02) y descarga del catálogo
  completo a pedido.
- Cuadrícula responsiva de 1 a 4 columnas que se adapta al ancho y a la escala
  del texto.

Pendientes: Pokémon Card, animaciones Hero, internacionalización fuera de la
trivia, mapa y onboarding.

## Pruebas y verificación

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Estado actual: análisis sin problemas y **159 pruebas** en verde (22/12/2026).

| Área | Pruebas |
|---|---|
| Capas y dependencias | [architecture_test.dart](test/architecture_test.dart) |
| Contratos y navegación | [contracts_test.dart](test/contracts_test.dart), [widget_test.dart](test/widget_test.dart) |
| GraphQL y paginación | [catalog_remote_source_test.dart](test/catalog_remote_source_test.dart) |
| Repositorio observable | [observable_catalog_repository_test.dart](test/observable_catalog_repository_test.dart), [drift_catalog_repository_contract_test.dart](test/data/local/drift_catalog_repository_contract_test.dart) |
| Base local | [app_database_test.dart](test/data/local/app_database_test.dart), [drift_catalog_local_store_test.dart](test/data/local/drift_catalog_local_store_test.dart) (sin duplicados, reversión), [drift_favorites_repository_test.dart](test/data/local/drift_favorites_repository_test.dart), [database_persistence_test.dart](test/data/local/database_persistence_test.dart) (reapertura), [migration_test.dart](test/drift/app_database/migration_test.dart) |
| Conectividad | [api_connectivity_service_test.dart](test/core/api_connectivity_service_test.dart), [graphql_health_check_test.dart](test/core/graphql_health_check_test.dart), [sync_activity_tracker_test.dart](test/core/sync_activity_tracker_test.dart), [connectivity_indicator_test.dart](test/app/connectivity_indicator_test.dart) |
| Pantalla del catálogo e imágenes | [catalog_page_test.dart](test/catalog_page_test.dart), [catalog_image_prefetcher_test.dart](test/catalog_image_prefetcher_test.dart) |
| Restauración (PA-13, PA-16) | [catalog_restore_test.dart](test/data/local/catalog_restore_test.dart) |
| Búsqueda, filtros y orden | [catalog_query_test.dart](test/data/local/catalog_query_test.dart) (SQL e índices), [catalog_search_test.dart](test/catalog_search_test.dart) (pantalla) |
| Preferencias de exploración | [exploration_preferences_test.dart](test/exploration_preferences_test.dart) |
| Trivia | [trivia_game_test.dart](test/trivia/trivia_game_test.dart) (reglas), [local_trivia_source_test.dart](test/trivia/local_trivia_source_test.dart) (Pokémon jugables), [trivia_page_test.dart](test/trivia/trivia_page_test.dart) (partida completa, tiempo, idiomas), [drift_trivia_progress_test.dart](test/data/local/drift_trivia_progress_test.dart) (ranking y logros persistentes) |
| Temas | [theme_test.dart](test/settings/theme_test.dart) |
| Accesibilidad | [accessibility_test.dart](test/accessibility/accessibility_test.dart) |
| Política de sincronización | [catalog_sync_coordinator_test.dart](test/catalog_sync_coordinator_test.dart) (vigencia, reconexión, periódica, sin conexión, peticiones simultáneas, fallos y reintentos con backoff) |
| Errores y reintentos | [remote_failure_test.dart](test/core/remote_failure_test.dart) (clasificación de fallos), [retry_policy_test.dart](test/core/retry_policy_test.dart) (esperas y máximo de intentos) |

**Pruebas manuales en dispositivo (Samsung Galaxy A34, Android 14)**

| Escenario | Resultado |
|---|---|
| PA-04: cargar 40 Pokémon, cierre forzado, modo avión, reabrir | Los 40 siguen visibles con nombre, número y tipos |
| PA-07: quitar el modo avión sin tocar la app | «Sin conexión» → «Sincronizando…» → «En línea» y la hora se actualiza |
| PA-10: imágenes tras reinicio sin conexión | Las 40 imágenes visibles, incluidas las que nunca se mostraron con red |
| PA-12 (parcial): indicador en catálogo, favoritos, trivia y detalle | Visible y fijo en todas |

## Limitaciones conocidas

- **Funcionalidades de la entrega final:** detalle completo y favoritos en la
  interfaz (el repositorio persistente ya existe).
- **Idiomas:** solo la trivia está en inglés; el resto, en español.
- **Reintentos en memoria:** si el sistema cierra la app durante una espera,
  el ciclo de reintentos se pierde y lo retoma el siguiente arranque.
  `Retry-After` solo se admite en segundos.
- **PA-08:** la API caída se simula al compilar (`POKEAPI_ENDPOINT`); no se
  puede activar y desactivar con la app abierta.
- **Inspector (PA-16):** `tool/db_inspector.sh` altera la base con la app
  cerrada, no en vivo.
- **Registros ajenos a PokéAPI:** una fila con un ID inexistente en PokéAPI no
  se borra en la comprobación.
- **Lectura del catálogo:** cada cambio repite la búsqueda completa; con 1 025
  Pokémon tarda menos de 50 ms.
- **Caché de imágenes:** si Android vacía la carpeta de caché por falta de
  espacio, las imágenes se vuelven a descargar en la siguiente sincronización.
- **Gestión de estado:** `Stream` y `StreamBuilder` en lugar de Riverpod o
  BLoC (ver [Tecnologías](#tecnologías-y-justificación)).

## Decisiones de arquitectura (ADR)

| ADR | Decisión |
|---|---|
| [ADR-0001](docs/adr/0001-persistencia-drift.md) | SQLite con Drift como persistencia local |
| [ADR-0002](docs/adr/0002-disponibilidad-graphql.md) | Detectar la disponibilidad real con una consulta GraphQL |
| [ADR-0003](docs/adr/0003-sincronizacion-del-catalogo.md) | Coordinar en un solo lugar cuándo se sincroniza el catálogo |
| [ADR-0004](docs/adr/0004-errores-y-reintentos.md) | Clasificar los fallos y reintentar con backoff exponencial |
| [ADR-0005](docs/adr/0005-restauracion-del-catalogo.md) | Restaurar los datos del catálogo comparando por campos |

## Uso de herramientas de IA

Utilizamos herramientas de inteligencia artificial como apoyo para elegir las
librerías que más convenían al proyecto, para saber cómo implementar ciertas
funcionalidades (por ejemplo, el almacenamiento local de los datos) y para
reconocer y evitar malas prácticas en el código. También la utilizamos para la elaboración de las documentaciones del proyecto.

## Historial por ticket

Qué se hizo en cada ticket de la entrega final y cómo probarlo:
[docs/tickets](docs/tickets/).

| Ticket | Qué aportó |
|---|---|
| KAN-7 / PKD-01 | Estructura por funcionalidades, navegación y contratos de dominio ([docs/architecture.md](docs/architecture.md)) |
| KAN-9 / PKD-03 | Consulta paginada del catálogo a PokéAPI por GraphQL, DTO y límite de 15 s |
| KAN-11 / PKD-05 | Pantalla del catálogo con estados de carga, vacío, error y «Reintentar»; cuadrícula de 1 a 4 columnas |
| KAN-12 / PKD-06 | Arranque sin bloqueos y «Cargar más» |
| KAN-10 / PKD-04 | `ObservableCatalogRepository`: GraphQL alimenta la fuente local y la pantalla solo la observa |
| KAN-8 / PKD-02 | Base SQLite con Drift, favoritos persistentes, metadatos y migraciones |
| KAN-13 / PKD-07 | Monitor de disponibilidad real, indicador global y actualización al reconectar |
| KAN-14 / PKD-08 | Caché de imágenes en disco y precarga para uso sin conexión |
| KAN-15 / PKD-09 | Esta documentación y los ADR |
| KAN-17 / PKD-11 | Coordinador de sincronización: arranque, reconexión, revisión periódica, regreso del segundo plano, apertura del detalle y actualización manual (arrastrar hacia abajo); vigencia de 15 min y peticiones simultáneas unidas |
| KAN-18 / PKD-12 | Fallos de dominio por tipo, reintentos con backoff exponencial (4 intentos: 2, 4 y 8 s), estado de error en `sync_metadata` y mensajes de error específicos en el catálogo |
| KAN-20 / PKD-14 | Indicador con procedencia de los datos separada de la conexión, tiempo mínimo de «Sincronizando…», comprobación inmediata tras un fallo y dirección de PokéAPI configurable |
| KAN-19 / PKD-13 | Comparación por campos con PokéAPI y restauración al iniciar, reconectar, abrir un detalle y cada 15 min; consulta 49 veces más liviana; `tool/db_inspector.sh` |
| KAN-28 / PKD-22 | Búsqueda con espera de 400 ms, filtros por tipo y generación, orden por número, nombre o total, aviso de catálogo parcial con «Descargar todo»; esquema 2 |
| KAN-29 / PKD-23 | Búsqueda, filtros y orden restaurados tras el cierre completo; esquema 3 |
| KAN-30 / PKD-24 | Reglas de la trivia sin widgets ni red: preguntas, tiempo, puntuación, final y mínimo de Pokémon para jugar |
| KAN-31 / PKD-25 | Interfaz de la trivia en español e inglés: silueta, cuenta regresiva, respuesta única, pausa y mensaje de datos insuficientes |
| KAN-32 / PKD-26 | Partidas, ranking y seis logros persistentes, separados del catálogo; esquema 4 |
| KAN-35 / PKD-29 | Temas claro y oscuro con selección persistente |
| KAN-34 / PKD-28 | Accesibilidad comprobada en cada pantalla con ambos temas y texto al 200 %; tarjetas como un solo botón y avisos del catálogo que se desplazan |
| KAN-38 / PKD-32 | Prueba que vigila las capas, revisión de calidad y [guía de defensa](docs/defensa.md); ensayos y medición en el teléfono, pendientes |
