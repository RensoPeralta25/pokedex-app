import 'trivia_result.dart';

/// Totales de todas las partidas guardadas.
final class TriviaStats {
  const TriviaStats({
    this.games = 0,
    this.correctAnswers = 0,
    this.bestScore = 0,
    this.bestStreak = 0,
    this.perfectGames = 0,
  });

  final int games;
  final int correctAnswers;
  final int bestScore;

  /// Aciertos seguidos más largos dentro de una misma partida.
  final int bestStreak;
  final int perfectGames;
}

/// Logros y el umbral que desbloquea cada uno (RF-TRV-04).
enum TriviaAchievement {
  firstGame(1),
  streak(5),
  highScore(1000),
  perfectGame(1),
  veteran(10),
  expert(50);

  const TriviaAchievement(this.target);

  final int target;

  /// Avance hacia [target] según los totales.
  int progress(TriviaStats stats) => switch (this) {
    firstGame || veteran => stats.games,
    streak => stats.bestStreak,
    highScore => stats.bestScore,
    perfectGame => stats.perfectGames,
    expert => stats.correctAnswers,
  };

  bool isReached(TriviaStats stats) => progress(stats) >= target;
}

/// Una fila del ranking local.
final class RankingEntry {
  const RankingEntry({
    required this.score,
    required this.correctAnswers,
    required this.totalQuestions,
    required this.playedAt,
  });

  final int score;
  final int correctAnswers;
  final int totalQuestions;
  final DateTime playedAt;
}

final class TriviaProgress {
  TriviaProgress({
    required List<RankingEntry> ranking,
    required this.stats,
    required Map<TriviaAchievement, DateTime> unlocked,
  }) : ranking = List.unmodifiable(ranking),
       unlocked = Map.unmodifiable(unlocked);

  /// Mejores partidas, de mayor a menor puntuación.
  final List<RankingEntry> ranking;
  final TriviaStats stats;

  /// Logros conseguidos y cuándo. Uno conseguido no se pierde.
  final Map<TriviaAchievement, DateTime> unlocked;
}

abstract interface class TriviaProgressRepository {
  /// Partidas que muestra el ranking.
  static const rankingSize = 10;

  Stream<TriviaProgress> watchProgress();

  /// Guarda la partida con sus respuestas y desbloquea los logros alcanzados,
  /// todo o nada. Devuelve los logros nuevos.
  Future<List<TriviaAchievement>> saveResult(TriviaResult result);
}
