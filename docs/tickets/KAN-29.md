# KAN-29 / PKD-23 — Preferencias de exploración entre sesiones

La búsqueda, los filtros y el orden se conservan al cerrar la app.

## Qué se hizo

- Se guardan con cada cambio y se restauran al abrir.
- «Restablecer» vuelve a la vista inicial.
- Una preferencia ilegible usa los valores iniciales.
- **Esquema 3:** tabla `preferences`, que la sincronización no toca.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/core/domain/preferences_store.dart` | Contrato para guardar preferencias |
| `lib/core/data/drift_preferences_store.dart` | Implementación con Drift |
| `lib/features/catalog/data/stored_exploration_preferences.dart` | Guarda la búsqueda como JSON |

## Cómo probarlo

- `flutter test test/exploration_preferences_test.dart`
- Filtrar, cerrar la app por completo y volver a abrirla.

## Para Javier

- Para guardar otra preferencia usa `PreferencesStore` con una clave nueva; no hace falta otra tabla.

*Se integra después de KAN-28.*
