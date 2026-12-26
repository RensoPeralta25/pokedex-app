import '../../../core/domain/pokemon_id.dart';

final class TriviaAnswer {
  const TriviaAnswer({
    required this.pokemonId,
    this.selectedId,
    this.points = 0,
  });

  /// El Pokémon de la silueta.
  final PokemonId pokemonId;

  /// Lo que eligió el usuario; null si se agotó el tiempo.
  final PokemonId? selectedId;
  final int points;

  bool get isCorrect => selectedId == pokemonId;
  bool get timedOut => selectedId == null;
}

final class TriviaResult {
  TriviaResult({
    required this.playedAt,
    required this.score,
    required List<TriviaAnswer> answers,
  }) : answers = List.unmodifiable(answers);

  final DateTime playedAt;
  final int score;
  final List<TriviaAnswer> answers;

  int get correctAnswers => answers.where((answer) => answer.isCorrect).length;
  int get totalQuestions => answers.length;
  bool get isPerfect => correctAnswers == totalQuestions;

  /// Aciertos seguidos más largos de la partida.
  int get bestStreak {
    var best = 0;
    var current = 0;
    for (final answer in answers) {
      current = answer.isCorrect ? current + 1 : 0;
      if (current > best) best = current;
    }
    return best;
  }
}
