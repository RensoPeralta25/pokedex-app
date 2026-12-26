# KAN-7 / PKD-01 — Base y contratos entre módulos

Estado: base implementada; acuerdos propuestos para revisión de ambos integrantes.
La participación verificable de ambos sigue pendiente: no se atribuyen commits ni
aprobaciones a alguien que no ha intervenido.

## Alcance

Proyecto ejecutable con navegación inicial Catálogo → Detalle y pestañas Catálogo,
Favoritos y Trivia. Las pantallas son mínimas para verificar la estructura y la
inyección. Los datos demo son explícitos y no requieren red.

No incluye el modelo de base de datos, GraphQL, sincronización, favoritos
persistentes, imágenes, filtros ni reglas de trivia. Esos cambios corresponden a
los siguientes tickets. No se crean capas vacías para funcionalidades aún no
implementadas; cada una incorporará domain/data cuando lo necesite.

## Organización y dirección de dependencias

| Ruta | Responsabilidad | Dependencias permitidas |
| --- | --- | --- |
| `lib/app/` | Composición, tema y navegación raíz | Flutter, contratos e implementaciones concretas |
| `lib/core/domain/` | Identidad y contrato de conectividad compartidos | Dart |
| `lib/core/data/` | Dobles de servicios compartidos | Dart y core/domain |
| `lib/features/catalog/domain/` | Entidades y contrato de catálogo | Dart y core/domain |
| `lib/features/catalog/data/` | Adaptadores de catálogo; ahora solo demo | Dominio; en otros tickets, red/persistencia |
| `lib/features/catalog/presentation/` | Vista inicial del catálogo | Flutter y contratos/entidades |
| `lib/features/favorites/` | Contrato, doble y vista mínima de favoritos | Misma separación domain/data/presentation |
| `lib/features/pokemon_detail/presentation/` | Destino inicial del detalle | Flutter y PokemonSummary |
| `lib/features/trivia/presentation/` | Destino reservado para trivia | Flutter |

El dominio no importa Flutter, GraphQL, bases de datos ni las capas data o
presentation. Las pantallas no instancian repositorios. `AppDependencies` reúne
las implementaciones en un solo punto y las entrega por constructor; se puede
inyectar un doble o adaptador real sin cambiar la pantalla. No hace falta agregar
un contenedor de servicios ni paquetes de gestión de estado en este ticket.

## Acuerdos de contratos

| Contrato | Acuerdo |
| --- | --- |
| `PokemonId` | Entero positivo, identidad por valor. Se usará el ID del recurso Pokémon, no el de especie, forma ni posición en una lista. Todo adaptador debe normalizar sus IDs a este tipo. |
| `PokemonSummary` | ID y nombre de un Pokémon, inmutables. Es el mínimo para navegar y compartir identidad. Campos de imagen, tipos y detalle se añadirán en sus tickets. |
| `CatalogSnapshot` | Lista inmutable de elementos disponibles, `hasMore` y `lastUpdated` opcional. La implementación real registrará la fecha UTC de la última actualización remota exitosa. `null` significa que no hay una actualización registrada. |
| `CatalogRepository.watchCatalog()` | Cada suscripción recibe el estado actual y las actualizaciones posteriores. En producción, la fuente observable será el almacenamiento local. Una vista vacía es válida. |
| `refresh()` | Actualiza la primera página y reinicia la paginación al completarse. Conserva la vista previa si falla. La reconciliación de páginas posteriores se implementará/documentará en PKD-04. |
| `loadNextPage()` | Solicita la próxima página; evita duplicados por ID. Si `hasMore` es falso, no hace nada. El repositorio real serializará las solicitudes concurrentes de páginas/actualización. |
| Errores de actualización | Los Futures fallan con una excepción; el consumidor decide cómo mostrarla. No se emite un catálogo vacío para ocultar un fallo de red. Errores de lectura local pueden emitirse por el Stream. Los tipos específicos de error se definirán con los adaptadores reales. |
| `FavoritesRepository.watchFavoriteIds()` | Conjunto actual inmutable y cambios posteriores, para todos los observadores. Los favoritos se relacionan por `PokemonId`. |
| `setFavorite(id, isFavorite: ...)` | Operación idempotente, no toggle: repetir `true` no elimina el favorito. En producción termina al persistir; un fallo mantiene el estado previo. |
| `ConnectivityService.watchStatus()` | Estado actual y cambios: `unknown`, `online`, `offline`. Disponibilidad de red no garantiza que GraphQL responda. |

Los consumidores cancelan sus suscripciones al salir. `StreamBuilder` lo hace por
las pantallas. El punto de composición posee los servicios; un futuro adaptador
que mantenga recursos añadirá su limpieza allí, no en el dominio.

## Implementaciones de demostración

- `DemoCatalogRepository`: tres Pokémon iniciales y una segunda página simulada
  en memoria. `watchCatalog()` emite la vista actual y la actualización cuando
  termina la carga de la segunda página.
- `DemoFavoritesRepository`: doble en memoria para verificar el contrato observable.
  No ofrece persistencia ni botones funcionales de favoritos en la aplicación.
  Expone dispose para liberar su controlador en las pruebas.
- `DemoConnectivityService`: emite unknown; no consulta el dispositivo.

El flujo de demostración de conectividad termina después de emitir `unknown`.
Los adaptadores reales mantendrán sus suscripciones para publicar cambios
durante su ciclo de vida.

## Colaboración y criterios de aceptación

| Criterio de KAN-7 | Evidencia o pendiente |
| --- | --- |
| Proyecto ejecutable con navegación inicial | AppShell y prueba de navegación a detalle y entre tres pestañas |
| Dominio independiente | Archivos domain en Dart puro, sin imports de infraestructura |
| Entidades, IDs, observación, actualización, favoritos y conectividad | Contratos anteriores y sus comentarios en código; pendiente revisión conjunta |
| Implementaciones sustituibles | Inyección por constructor y prueba con otro catálogo |
| Contribuciones verificables de ambos | Pendiente participación real del segundo integrante |

Reparto sugerido para completar este mismo ticket: un integrante implementa la
base; el otro revisa los contratos, ejecuta las pruebas y aporta un commit con
ajustes justificados o deja su revisión en el PR. No marcar este último criterio
como completado hasta contar con esa evidencia y el acuerdo de ambos.

## Comprobación local

Ejecutar desde la raíz del repositorio:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter run
```

Las pruebas cubren identidad compartida, inmutabilidad, observación de favoritos,
idempotencia, navegación y sustitución del repositorio desde la raíz. El dominio
se puede revisar comprobando que sus imports solo apuntan a Dart y a otros archivos de dominio.

## Resultado de verificación en esta sesión

- Análisis estático directo con el Dart del SDK instalado: sin problemas.
- Formato de `lib/` y `test/`: sin cambios pendientes.
- Comprobación ejecutable directa en Dart: identidad, inmutabilidad, varios
  observadores, suscriptor tardío, idempotencia, eliminación, catálogo demo y
  conectividad correctos.
- Las pruebas Flutter están escritas, pero el ejecutor no pudo iniciarse porque
  este entorno impide abrir su socket local. No se considera verificada la
  navegación en ejecución hasta correr `flutter test` fuera de esta restricción.

## KAN-9 / PKD-03 — Fuente remota del catálogo

`PokeApiCatalogSource.fetchPage()` consulta PokéAPI GraphQL
(`https://graphql.pokeapi.co/v1beta2`). El DTO valida y convierte cada registro
en un `PokemonSummary`. El ID del recurso identifica al Pokémon y el ID de su
especie se conserva aparte como número nacional. La consulta pide la variedad
por defecto de cada especie. Obtiene los tipos en orden de ranura y las
referencias al arte oficial y al sprite frontal cuando están disponibles.

La consulta ordena por número nacional e ID para que los desplazamientos sean
estables. Comienza en `offset = 0`, con 20 Pokémon por página de forma
predeterminada. Pide un registro adicional para detectar si existe otra página.
Entrega como máximo `pageSize` registros y un `nextOffset` nulo al llegar al
final. El consumidor pasa ese desplazamiento a la próxima llamada y solo
lo avanza después de guardar la página correctamente.

El cliente limita a 15 segundos la conexión, la respuesta y la lectura del
cuerpo en conjunto. Reporta los errores HTTP, de tiempo de espera y de formato.
La fuente rechaza respuestas con errores GraphQL, incluso si incluyen datos
parciales. KAN-10 conectará esta fuente con la persistencia y el repositorio
observable. La fuente remota se puede comprobar con respuestas de prueba
inyectadas mediante el constructor.

## KAN-17 / PKD-11 — Coordinación de la sincronización

`CatalogSyncCoordinator` decide *cuándo* se sincroniza el catálogo y delega en
`CatalogRepository.refresh()`, que ya resuelve el *cómo*. Vive en
`features/catalog/data/` porque administra temporizadores y suscripciones, como
`ApiConnectivityService`; recibe el repositorio y `ConnectivityService` por
constructor y no conoce la red ni la base de datos.

Seis disparadores piden la sincronización: arranque, reconexión, revisión
periódica, regreso del segundo plano, apertura del detalle y petición del
usuario. Los dos últimos nacen de un gesto; arranque, reconexión y revisión
periódica los activa `start()` desde `main()`, y el regreso del segundo plano lo
detecta un `AppLifecycleListener` en `AppShell`. La vigencia de
los datos locales es de 15 minutos y se mide contra
`sync_metadata.last_success_at`, de modo que persiste entre ejecuciones; desde
KAN-19 solo la respeta el regreso del segundo plano (ver ADR-0005). Las solicitudes que coinciden con una
descarga en curso comparten ese trabajo en lugar de encolar otro, así que no se
duplica la sincronización de un recurso.

`CatalogPage` deja de decidir y pasa a pedir a través del contrato de dominio
`CatalogSync`, sin conocer la clase concreta: el arrastre hacia abajo y el botón
de reintento envían `manual`, y abrir el detalle llama a `verifyPokemon(id)`
(KAN-19). Cuando no
recibe coordinador conserva su camino propio —actualizarse al montarse y al
reconectar—, por lo que sigue siendo utilizable y comprobable de forma aislada.

Los acuerdos completos, con la tabla de disparadores, las cifras de vigencia y
frecuencia, el reparto entre carga inicial y descarga bajo demanda y los límites
conocidos, están en
[ADR-0003](adr/0003-sincronizacion-del-catalogo.md).

## KAN-18 / PKD-12 — Errores y reintentos

`ObservableCatalogRepository` traduce cualquier fallo con `toSyncFailure`
(`core/data/remote_failure.dart`) antes de devolverlo, y registra su tipo en
`sync_metadata.status`. Así la presentación y el coordinador solo conocen
`SyncFailure` (`core/domain`), nunca `dart:io` ni Drift.

`CatalogSyncCoordinator` usa `RetryPolicy` para programar reintentos de los
fallos transitorios: 4 intentos con esperas de 2, 4 y 8 s. El primer fallo
llega de inmediato a quien lo pidió; los reintentos corren en segundo plano y
se cancelan si el usuario pulsa «Reintentar» o si vuelve la conexión, que abren
un ciclo nuevo. Los detalles están en
[ADR-0004](adr/0004-errores-y-reintentos.md).

## Entrega final — Módulos agregados

| Módulo | Contrato de dominio | Implementación |
|---|---|---|
| Restauración (KAN-19) | `CatalogSync.verifyPokemon`, `CatalogRepository.refreshPokemon` | `DriftCatalogLocalStore.reconcile` ([ADR-0005](adr/0005-restauracion-del-catalogo.md)) |
| Exploración (KAN-28, KAN-29) | `CatalogQuery`, `ExplorationPreferences` | SQL en `DriftCatalogLocalStore`; `StoredExplorationPreferences` |
| Preferencias (KAN-29) | `PreferencesStore` | `DriftPreferencesStore` |
| Trivia (KAN-30 a KAN-32) | `TriviaGame`, `TriviaPokemonSource`, `TriviaProgressRepository` | `LocalTriviaSource`, `DriftTriviaProgressRepository` |
| Temas (KAN-35) | `ThemePreferenceRepository` | `StoredThemePreference` |

[architecture_test.dart](../test/architecture_test.dart) falla si un archivo
importa una capa que no le corresponde. La única excepción es
`core/presentation/pokemon_image.dart`, que une los widgets con la caché de
imágenes.
