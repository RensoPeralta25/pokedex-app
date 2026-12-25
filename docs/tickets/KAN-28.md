# KAN-28 / PKD-22 — Búsqueda, filtros y orden

Todo se resuelve en SQLite, así que funciona sin conexión.

## Qué se hizo

- Búsqueda por nombre, con espera de 400 ms.
- Filtros por hasta dos tipos y por generación.
- Orden por número, nombre o total de estadísticas.
- Aviso de catálogo parcial y botón «Descargar todo».
- **Esquema 2:** columnas `generation` y `base_stat_total`, con migración.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/features/catalog/domain/catalog_query.dart` | Describe la búsqueda |
| `lib/features/catalog/data/local/drift_catalog_local_store.dart` | La convierte en SQL |
| `lib/features/catalog/presentation/catalog_search_header.dart` | Buscador y avisos |
| `lib/features/catalog/presentation/catalog_filter_sheet.dart` | Hoja de filtros |

## Cómo probarlo

- `flutter test test/catalog_search_test.dart test/data/local/catalog_query_test.dart`
- Pulsar «Descargar todo», activar el modo avión y combinar filtros.

## Para Javier

- `watchCatalog()` acepta ahora un `CatalogQuery` opcional.
- `pokemon_labels.dart` tiene los nombres de los tipos en español; reutilízalos en el detalle.

*Se integra después de KAN-19.*
