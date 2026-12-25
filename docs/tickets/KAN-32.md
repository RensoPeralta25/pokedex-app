# KAN-32 / PKD-26 — Ranking y logros

Las partidas se guardan en el dispositivo y no dependen del catálogo.

## Qué se hizo

- Ranking con las 10 mejores partidas.
- Seis logros: 1 partida, 5 seguidas, 1 000 puntos, partida perfecta, 10 partidas y 50 aciertos.
- La partida se guarda al responder la última pregunta, en una transacción.
- **Esquema 4:** `trivia_results`, `trivia_answers` y `trivia_achievements`.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/features/trivia/domain/trivia_progress.dart` | Logros y umbrales |
| `lib/features/trivia/data/local/trivia_tables.dart` | Tablas |
| `lib/features/trivia/data/local/drift_trivia_progress_repository.dart` | Guarda y calcula |
| `lib/features/trivia/presentation/trivia_progress_page.dart` | Pantalla de ranking y logros |

## Cómo probarlo

- `flutter test test/data/local/drift_trivia_progress_test.dart`
- Terminar una partida, cerrar la app y abrir «Ranking y logros».

## Para Javier

- **La base queda en la versión 4.** Las tablas de KAN-21 deben ir en la **versión 5**: subir `schemaVersion`, ejecutar `dart run build_runner build` y `dart run drift_dev make-migrations`, y agregar `from4To5` en `app_database.dart`.

*Se integra después de KAN-31.*
