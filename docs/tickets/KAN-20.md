# KAN-20 / PKD-14 — Cuatro estados del indicador global

Amplía el indicador de KAN-13 para separar la conexión de la procedencia de los datos.

## Qué se hizo

- La segunda línea dice «Datos de PokéAPI» o «Datos guardados», con la hora.
- Una descarga fallida adelanta la comprobación del servicio.
- «Sincronizando…» dura al menos 800 ms para no parpadear.
- La dirección de PokéAPI es una sola y se puede cambiar al compilar.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/app/connectivity_indicator.dart` | Indicador y procedencia de los datos |
| `lib/core/data/api_connectivity_service.dart` | `recheck()` adelanta la comprobación |
| `lib/core/data/poke_api_endpoint.dart` | Dirección de PokéAPI |

## Cómo probarlo

- `flutter test test/app/connectivity_indicator_test.dart`
- API caída con red activa: `flutter run --dart-define=POKEAPI_ENDPOINT=http://127.0.0.1:9`

## Para Javier

- Usa `pokeApiEndpoint` en cualquier consulta nueva; así la simulación de API caída también la cubre.
- Ese comando sirve de base para el criterio 1 de KAN-36.

*Se integra después de KAN-18.*
