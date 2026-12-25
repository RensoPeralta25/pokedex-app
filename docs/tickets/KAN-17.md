# KAN-17 / PKD-11 — Actualización automática y manual del catálogo

El repositorio ya sabía **cómo** descargar; faltaba decidir **cuándo**. Esa decisión salió de la pantalla y vive en un coordinador.

## Qué se hizo

- Se actualiza al iniciar, al reconectar, cada 15 minutos y al volver del segundo plano.
- Arrastrar el catálogo hacia abajo actualiza a mano.
- Los pedidos que coinciden comparten una sola descarga.
- La navegación nunca espera a la red.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/features/catalog/data/catalog_sync_coordinator.dart` | Decide cuándo sincronizar |
| `lib/features/catalog/domain/catalog_sync.dart` | Contrato que usa la pantalla |
| `lib/features/catalog/domain/catalog_sync_trigger.dart` | Motivos para sincronizar |
| `docs/adr/0003-sincronizacion-del-catalogo.md` | Decisión y alternativas |

## Cómo probarlo

- `flutter test test/catalog_sync_coordinator_test.dart`
- Arrastrar el catálogo hacia abajo: cambia la hora de la última actualización.
- Activar y quitar el modo avión sin tocar la app: sincroniza sola.

## Para Javier

- Una pantalla pide la actualización con `CatalogSync`, no llama a `refresh()` directamente.
- KAN-19 cambia después parte de esta política: la comprobación al abrir un detalle pasa a ser por Pokémon.

*Se integra después de `develop`.*
