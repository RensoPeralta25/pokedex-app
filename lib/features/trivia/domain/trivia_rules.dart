/// Reglas de «¿Quién es este Pokémon?» (RF-TRV-02, RF-TRV-05).
final class TriviaRules {
  const TriviaRules({
    this.questions = 10,
    this.options = 4,
    this.timeLimit = const Duration(seconds: 15),
    this.minimumPokemon = 10,
    this.pointsPerHit = 100,
    this.pointsPerSecondLeft = 5,
  }) : assert(questions > 0),
       assert(options > 1),
       assert(minimumPokemon >= questions && minimumPokemon >= options);

  /// Preguntas por partida. La partida termina al responder la última.
  final int questions;

  /// Nombres entre los que se elige; solo uno es correcto.
  final int options;

  /// Tiempo por pregunta. Al agotarse cuenta como fallo.
  final Duration timeLimit;

  /// Pokémon con imagen local necesarios para jugar. Permite una partida sin
  /// repetir ninguno.
  final int minimumPokemon;

  final int pointsPerHit;

  /// Premio a la rapidez, por cada segundo completo que sobró.
  final int pointsPerSecondLeft;

  /// Un fallo o un tiempo agotado no suma ni resta.
  int pointsFor(Duration elapsed) {
    final left = timeLimit - elapsed;
    return pointsPerHit +
        (left.isNegative ? 0 : left.inSeconds) * pointsPerSecondLeft;
  }

  bool canPlay(int available) => available >= minimumPokemon;
}
