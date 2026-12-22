# Guía de defensa (KAN-38 / PKD-32)

15 minutos: **5 de dominio técnico (eliminatorios)** y 10 de demostración. Los
dos integrantes participan en ambas partes y cada uno debe poder explicar los
módulos del otro.

## 1. El recorrido de un dato (memorizar)

1. `CatalogSyncCoordinator` decide que toca sincronizar y llama a
   `CatalogRepository.refresh()`.
2. `PokeApiCatalogSource` pide una página por GraphQL con
   `PokeApiGraphqlClient` (límite de 15 s).
3. `PokemonCatalogDto` valida cada registro y lo convierte en `PokemonSummary`.
4. `DriftCatalogLocalStore` compara con lo guardado y escribe lo que difiere en
   una transacción.
5. Drift avisa del cambio, `watchCatalog()` emite una vista nueva y
   `CatalogPage` se redibuja. La pantalla nunca vio la respuesta de red.

## 2. Preguntas probables

| Pregunta | Respuesta corta | Dónde |
|---|---|---|
| ¿Cuál es la fuente de verdad? | La base local: las pantallas solo observan repositorios | `observable_catalog_repository.dart` |
| ¿Cómo detectan un dato alterado (OF-19)? | Se compara campo por campo con PokéAPI y se escribe solo lo distinto | `drift_catalog_local_store.dart`, `_differences` |
| ¿Cuándo comprueban (OF-20)? | Al iniciar, al reconectar, cada 15 min y al abrir un detalle | `catalog_sync_coordinator.dart` |
| ¿Por qué no un hash? | Alterar la fila no cambia el hash guardado: habría que recalcularlo igual | ADR-0005 |
| ¿Qué pasa si se corta a mitad? | Cada página es una transacción; la fecha solo avanza si terminó todo, y se reinicia | ADR-0004, ADR-0005 |
| ¿Cómo evitan descargas duplicadas? | La descarga en curso se guarda en `_inFlight` y los demás pedidos la comparten | `catalog_sync_coordinator.dart` |
| ¿Cómo reintentan? | 4 intentos con esperas de 2, 4 y 8 s, solo en fallos transitorios | `retry_policy.dart`, `sync_failure.dart` |
| ¿«En línea» es tener Wi-Fi? | No: una consulta GraphQL debe responder bien | `graphql_health_check.dart` |
| ¿Por qué Drift? | Relaciones, índices, transacciones y consultas observables | ADR-0001 |
| ¿Por qué sin Riverpod ni BLoC? | `Stream`, `ValueNotifier` y `ChangeNotifier` bastan; los contratos permiten cambiarlo | README, Tecnologías |
| ¿Cómo garantizan que la sincronización no toque favoritos ni trivia? | Tablas sin clave foránea hacia `pokemon`, y `reconcile` solo escribe en las del catálogo | `trivia_tables.dart`, `favorites_table.dart` |
| ¿Qué usa la trivia sin red? | Solo Pokémon cuya imagen ya está en disco | `local_trivia_source.dart` |

## 3. «¿Dónde lo cambiaría?»

| Cambio pedido | Archivo |
|---|---|
| Comprobar cada 5 min | `period` en `CatalogSyncCoordinator` |
| Más reintentos u otra espera | `RetryPolicy` |
| Otro tiempo límite de red | `timeout` en `PokeApiGraphqlClient` |
| Trivia de 5 preguntas o 10 s | `TriviaRules` |
| Un logro nuevo | `TriviaAchievement`; el compilador señala los textos que faltan |
| Un campo más en el catálogo | consulta → DTO → `PokemonSummary` → tabla con migración → `_differences` |

## 4. Demostración

Preparar antes: teléfono con el catálogo completo («Descargar todo») e imágenes
vistas, versión debug instalada, `adb` conectado y la consola filtrada por
`[sync]`.

| Escenario | Cómo |
|---|---|
| PA-01, PA-15 | `adb shell pm clear com.example.dart_final_project`, con y sin red |
| PA-03, PA-04, PA-05, PA-10 | Modo avión, cierre forzado, reabrir, buscar y filtrar |
| PA-07 | Quitar el modo avión sin tocar la app |
| PA-08, PA-12 | `flutter run --dart-define=POKEAPI_ENDPOINT=http://127.0.0.1:9` |
| PA-09 | «Descargar todo» y modo avión a mitad; al volver, continuar |
| PA-11 | Partida completa en modo avión |
| PA-13 | `tool/db_inspector.sh count`, arrastrar hacia abajo tres veces, `count` |
| PA-14 | Desplazar y cambiar de pestaña durante «Descargar todo» |
| PA-16 | `tool/db_inspector.sh alter 25 HACKEADO` y abrir la app |

## 5. Lista de cierre

- [x] `flutter analyze` sin avisos y `dart format` sin cambios (22/12/2026).
- [x] Capas vigiladas por [architecture_test.dart](../test/architecture_test.dart).
- [x] Errores de infraestructura traducidos a `SyncFailure`.
- [ ] Integrar detalle y favoritos (KAN-21 a KAN-27, KAN-33) y repetir todo.
- [ ] Medir el desplazamiento y la memoria con DevTools en modo profile
      (`flutter run --profile`): catálogo completo, durante «Descargar todo».
- [ ] Ejecutar PA-01 a PA-16 en el teléfono y anotar el resultado (KAN-36).
- [ ] Dos ensayos de 15 minutos, cambiando quién explica cada módulo.
- [ ] Teléfono cargado, con datos sincronizados y la trivia jugable.
