# KAN-18 / PKD-12 — Recuperación ante errores e interrupciones

Cada fallo tiene un tipo, y los transitorios se reintentan solos.

## Qué se hizo

- Se distinguen: sin conexión, timeout, servicio caído, límite de tasa, error GraphQL, respuesta parcial y respuesta inválida.
- Hasta 4 intentos, con esperas de 2, 4 y 8 segundos.
- Sin conexión no se reintenta: se espera la reconexión.
- Una interrupción no deja datos a medias; la operación se reinicia.
- La pantalla explica qué falló.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/core/domain/sync_failure.dart` | Tipos de fallo |
| `lib/core/data/remote_failure.dart` | Traduce errores técnicos a esos tipos |
| `lib/core/domain/retry_policy.dart` | Intentos y esperas |
| `docs/adr/0004-errores-y-reintentos.md` | Decisión y alternativas |

## Cómo probarlo

- `flutter test test/core`
- Modo avión y arrastrar hacia abajo: aparece «No hay conexión a Internet.».
- En la consola, los intentos salen con el prefijo `[sync]`.

## Para Javier

- En KAN-21, traduce los errores con `toSyncFailure()`: la pantalla solo debe recibir `SyncFailure`.

*Se integra después de KAN-17.*
