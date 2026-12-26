# KAN-30 / PKD-24 — Reglas de la trivia

La lógica de «¿Quién es este Pokémon?», sin widgets ni red.

## Qué se hizo

- 10 preguntas de 15 segundos, con 4 opciones y sin repetir Pokémon.
- 100 puntos por acierto y 5 por cada segundo completo restante; un fallo no resta.
- Hacen falta 10 Pokémon con imagen guardada para jugar.
- Una segunda respuesta a la misma pregunta se ignora.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/features/trivia/domain/trivia_rules.dart` | Valores de las reglas |
| `lib/features/trivia/domain/trivia_game.dart` | Partida en curso |
| `lib/features/trivia/data/local_trivia_source.dart` | Elige Pokémon con imagen en disco |

## Cómo probarlo

- `flutter test test/trivia`
- En esta rama todavía no hay pantalla: llega con KAN-31.

## Para Javier

- Para cambiar tiempo, preguntas o puntos basta con `TriviaRules`.

*Se integra después de KAN-29.*
