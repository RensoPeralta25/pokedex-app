# ADR-0005 — Restaurar los datos del catálogo comparando por campos

- **Estado:** aceptada
- **Fecha:** 22/12/2026
- **Ticket:** KAN-19 / PKD-13
- **Requisitos:** OF-19 a OF-21; PS-11, PS-12; PA-13, PA-16

## Contexto

PokéAPI es la autoridad del catálogo: si un dato local cambia, la aplicación
debe detectarlo y restaurarlo al iniciar, al reconectar, al abrir el detalle y
periódicamente (OF-20). Hasta KAN-18, `refresh()` solo reescribía la primera
página, el arranque se saltaba la descarga con datos de menos de 15 minutos y
abrir el detalle no comprobaba el Pokémon abierto.

## Alternativas consideradas

| Opción | A favor | En contra |
|---|---|---|
| Sobrescribir todo en cada actualización | Muy simple | No detecta nada: no se puede mostrar qué se restauró; reescribe filas iguales |
| Guardar un hash por registro | Comparación barata | Si alguien altera la fila, el hash guardado sigue igual: hay que recalcularlo o comparar con el remoto de todos modos; exige migración |
| **Comparar por campos con la respuesta remota** | Detecta cualquier diferencia, dice cuál fue y escribe solo lo distinto | Hay que pedir los datos remotos |

## Decisión

- **Comparación:** `DriftCatalogLocalStore.reconcile` lee los registros
  locales, compara nombre, número, tipos, arte y sprite con los de PokéAPI, y
  escribe solo los que faltan o difieren. Prevalece siempre el dato remoto.
- **Alcance de `refresh()`:** recorre en lotes de 100 todo lo descargado, no
  solo la primera página. El desplazamiento guardado no retrocede y la fecha de
  última sincronización solo avanza si se comprobó todo.
- **Consulta más liviana:** se piden solo las dos direcciones de imagen con
  `sprites(path: …)` en lugar del JSON completo. Medido el 22/12/2026, un lote
  de 100 pasó de 2.5 MB a 52 KB; por eso comprobar todo es viable.
- **Constancia:** cada corrección se registra en consola:
  `[sync] Dato restaurado desde PokéAPI: #25 (nombre: HACKEADO → pikachu)`.

| Momento (OF-20) | Qué se comprueba |
|---|---|
| Iniciar la app | Todo lo descargado, aunque los datos sean recientes |
| Recuperar la conexión | Todo lo descargado |
| Cada 15 min con servicio | Todo lo descargado |
| Abrir un detalle | Ese Pokémon (`CatalogSync.verifyPokemon`) |
| Volver del segundo plano | Todo, solo si pasaron 15 min o más |

La interfaz se entera por la base local: el catálogo observa `watchCatalog()` y
el detalle, `watchPokemon(id)`.

**Datos del usuario (OF-21).** `reconcile` solo escribe en `pokemon`, `types` y
`pokemon_types`. Favoritos, preferencias y trivia están en tablas sin clave
foránea hacia `pokemon`.

## Consecuencias

- `pokemon.updated_at` indica cuándo cambió la fila, no cuándo se comprobó; la
  hora de la comprobación es `sync_metadata.last_success_at`.
- Una fila con un ID que PokéAPI no conoce no se borra. Eliminarla pondría en
  riesgo registros que otras funciones guarden en la misma tabla.
- El detalle completo (KAN-21) debe comparar sus propias tablas en su
  repositorio; puede reutilizar el momento llamando desde `verifyPokemon`.

## Demostración (PA-16)

Con la versión debug instalada:

```sh
tool/db_inspector.sh alter 25 HACKEADO   # cierra la app y altera nombre y tipo
```

1. Abrir la app en modo avión: se ve `HACKEADO`.
2. Quitar el modo avión: la reconexión restaura el nombre y el tipo.
3. `tool/db_inspector.sh show 25` confirma la fila; `count`, los conteos.
