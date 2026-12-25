# KAN-19 / PKD-13 — Restauración de datos alterados

PokéAPI es la autoridad: si un dato local del catálogo cambia, la app lo detecta y lo restaura. Es requisito indispensable (OF-19).

## Qué se hizo

- Compara campo por campo lo descargado con PokéAPI y escribe solo lo que difiere.
- Comprueba al iniciar, al reconectar, cada 15 minutos y al abrir un detalle.
- La consulta pide solo las imágenes que se usan: 52 KB por cada 100 Pokémon en vez de 2.5 MB.
- Los favoritos no se tocan.
- Un script cuenta y altera registros para la demostración.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/features/catalog/data/local/drift_catalog_local_store.dart` | `reconcile` compara y corrige |
| `lib/features/catalog/data/observable_catalog_repository.dart` | Recorre todo lo descargado |
| `tool/db_inspector.sh` | Inspector para PA-13 y PA-16 |
| `docs/adr/0005-restauracion-del-catalogo.md` | Decisión y alternativas |

## Cómo probarlo

- `flutter test test/data/local/catalog_restore_test.dart`
- `tool/db_inspector.sh alter 25 HACKEADO` y abrir la app: en modo avión se ve alterado; con red se restaura. Requiere `adb`, `sqlite3` y la versión debug. El script solo se probó con un `adb` simulado.

## Para Javier

- Al abrir un detalle ya se llama a `CatalogSync.verifyPokemon(id)`. En KAN-21 hay que comparar ahí también las tablas del detalle.
- La página de detalle recibe los cambios de la base mediante `watchPokemon(id)`.

*Se integra después de KAN-20.*
