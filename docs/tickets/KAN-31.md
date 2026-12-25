# KAN-31 / PKD-25 — Interfaz bilingüe de la trivia

La pantalla para jugar, en español e inglés.

## Qué se hizo

- Silueta, cuenta regresiva, puntuación y resultado.
- El idioma se cambia desde la barra superior y se recuerda.
- El tiempo se pausa al cambiar de pestaña o salir de la app.
- Si faltan datos, explica cuántos y lleva al catálogo.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/features/trivia/presentation/trivia_controller.dart` | Une las reglas con el reloj |
| `lib/features/trivia/presentation/trivia_page.dart` | Pantalla y sus fases |
| `lib/features/trivia/presentation/trivia_strings.dart` | Textos en ambos idiomas |
| `lib/core/presentation/pokemon_image.dart` | Imagen con respaldo, compartida |

## Cómo probarlo

- `flutter test test/trivia/trivia_page_test.dart`
- Jugar una partida completa en modo avión.

## Para Javier

- `PokemonImage` salió de la tarjeta del catálogo: úsala en el detalle y en favoritos para tener caché y respaldo.
- Un texto nuevo en `TriviaStrings` no compila hasta estar en los dos idiomas.

*Se integra después de KAN-30.*
