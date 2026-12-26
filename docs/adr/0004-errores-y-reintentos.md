# ADR-0004 — Clasificar los fallos y reintentar con backoff exponencial

- **Estado:** aceptada
- **Fecha:** 16/12/2026
- **Ticket:** KAN-18 / PKD-12
- **Requisitos:** OF-15; RNF-RES-01 a RNF-RES-06; RNF-CAL-03; PS-07, PS-10

## Contexto

Tras KAN-17, `CatalogSyncCoordinator` decide cuándo sincronizar, pero cualquier
fallo terminaba igual: la excepción original (`SocketException`,
`TimeoutException`, `HttpException`, `StateError`, `FormatException`) llegaba a
la pantalla y nadie volvía a intentar hasta el siguiente disparador. Eso
incumplía tres cosas:

- la presentación recibía excepciones de infraestructura (RNF-CAL-03);
- no se distinguía un timeout de un error GraphQL o de un límite de tasa
  (RNF-RES-05);
- no había reintentos con backoff ni máximo de intentos (RNF-RES-02, OF-15).

## Alternativas consideradas

| Opción | A favor | En contra |
|---|---|---|
| Reintentar dentro del cliente HTTP | Transparente para el resto | Un `refresh()` podía tardar más de un minuto con la pantalla esperando; el reintento no ve la conectividad ni los pedidos del usuario |
| Usar un paquete de reintentos (`retry`) | Probado | Una dependencia más para ~40 líneas; no conoce la vigencia, la reconexión ni la unión de pedidos simultáneos |
| **Clasificar en data y reintentar en el coordinador** | El coordinador ya conoce conectividad, disparadores y descargas en curso; el primer fallo llega al usuario de inmediato | El coordinador crece |

## Decisión

### 1. Un fallo de dominio con tipo

[`SyncFailure`](../../lib/core/domain/sync_failure.dart) lleva un
`SyncFailureKind`. La única traducción desde excepciones de infraestructura es
[`toSyncFailure`](../../lib/core/data/remote_failure.dart), y la aplica
`ObservableCatalogRepository`: la presentación y el coordinador solo ven
`SyncFailure`.

| Tipo | Origen | ¿Transitorio? |
|---|---|---|
| `noConnection` | `SocketException` sin DNS o sin ruta | No: se reanuda al reconectar |
| `timeout` | `TimeoutException` (15 s, RNF-RES-01) o HTTP 408 | Sí |
| `serviceUnavailable` | HTTP 5xx, conexión rechazada o cortada, TLS | Sí |
| `rateLimited` | HTTP 429, con `Retry-After` en segundos si viene | Sí |
| `partialResponse` | `errors` **con** `data` | Sí |
| `graphql` | `errors` **sin** `data` | No |
| `invalidResponse` | JSON o página con forma inesperada, otros HTTP 4xx | No |
| `unexpected` | Cualquier otro fallo, incluido el de la base local | No |

Para distinguir las respuestas el cliente lanza `RemoteHttpException` (con
el código y `Retry-After`) y la fuente lanza `GraphqlResponseException` (con
`partial`).

### 2. Backoff exponencial con límite

[`RetryPolicy`](../../lib/core/domain/retry_policy.dart):

- **4 intentos por ciclo:** el original y 3 reintentos.
- **Esperas de 2 s, 4 s y 8 s** (se duplican), con tope de 30 s.
- Si el servicio envía `Retry-After` mayor, se espera eso.
- Sin *jitter*: hay un solo cliente por dispositivo.

Peor caso de un ciclo con timeouts: 4 × 15 s + 14 s ≈ 74 s, siempre en segundo
plano.

### 3. Dónde se reintenta

El primer fallo se entrega de inmediato a quien pidió la sincronización (la
pantalla muestra el error) y el coordinador programa el reintento con un
`Timer`. Cada intento y cada espera se registran en consola con el prefijo
`[sync]` (evidencia de PA-08).

- **El usuario o la reconexión** cancelan el reintento pendiente y abren un
  ciclo nuevo de inmediato: nadie espera el backoff para pulsar «Reintentar».
- **Los disparadores automáticos** (arranque, periódico, detalle, regreso del
  segundo plano) no adelantan un reintento ya programado.
- **Sin conexión** no se reintenta: el reintento que encuentre el estado
  `offline` se cancela y la reconexión abre otro ciclo.
- **Al agotar los intentos** el ciclo termina; lo retoma el siguiente
  disparador.

### 4. Interrupciones: reinicio, no reanudación (PS-07)

Cada página se guarda en una transacción junto con `next_offset` y
`last_success_at` (RNF-RES-04). Una interrupción —sin red, timeout o la app
cerrada a mitad— deja la página anterior completa y nunca una a medias. La
política es **reiniciar la operación**: `refresh()` vuelve a pedir la página 1 y
`loadNextPage()` la página indicada por el `next_offset` guardado. Como la
escritura es un *upsert* por ID, repetirla no duplica registros.

### 5. Estado persistido (PS-10)

`sync_metadata.status` guarda `success` o `failed:<tipo>` (por ejemplo
`failed:timeout`). Registrar el fallo solo escribe esa columna: conserva
`last_success_at` y `next_offset`. Usa la columna existente, así que no hay
migración de esquema.

## Consecuencias

**Positivas**
- La pantalla explica el fallo («PokéAPI tardó demasiado en responder.») además
  del mensaje general.
- La app se recupera sola, sin reiniciarla (RNF-RES-06).
- Toda la política cabe en dos clases sin dependencias de Flutter ni de red y se
  prueba con temporizadores cortos.

**Negativas / a vigilar**
- Los reintentos viven en memoria: si el sistema cierra la app durante la
  espera, el ciclo se pierde y lo retoma el siguiente arranque.
- `Retry-After` con fecha HTTP se ignora (se usa el backoff calculado).
- La limitación de tasa se detecta por HTTP 429; si PokéAPI la informara dentro
  de `errors` con HTTP 200, se clasificaría como `graphql`.
- La simulación de la API caída con red activa (PA-08) es de PKD-30 (KAN-36).
