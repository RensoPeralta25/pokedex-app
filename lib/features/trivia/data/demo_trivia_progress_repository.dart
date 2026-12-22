import '../../../core/data/demo_value.dart';
import '../domain/trivia_progress.dart';
import '../domain/trivia_result.dart';

/// Doble en memoria; sus resultados se pierden al cerrar la aplicación.
final class DemoTriviaProgressRepository implements TriviaProgressRepository {
  final _progress = DemoValue(
    TriviaProgress(ranking: [], stats: const TriviaStats(), unlocked: {}),
  );
  final results = <TriviaResult>[];

  @override
  Stream<TriviaProgress> watchProgress() => _progress.watch();

  @override
  Future<List<TriviaAchievement>> saveResult(TriviaResult result) async {
    results.add(result);
    final before = _progress.value;
    int max(int a, int b) => a > b ? a : b;
    final stats = TriviaStats(
      games: before.stats.games + 1,
      correctAnswers: before.stats.correctAnswers + result.correctAnswers,
      bestScore: max(before.stats.bestScore, result.score),
      bestStreak: max(before.stats.bestStreak, result.bestStreak),
      perfectGames: before.stats.perfectGames + (result.isPerfect ? 1 : 0),
    );
    final reached = [
      for (final achievement in TriviaAchievement.values)
        if (!before.unlocked.containsKey(achievement) &&
            achievement.isReached(stats))
          achievement,
    ];
    _progress.update(
      TriviaProgress(
        ranking: [
          ...before.ranking,
          RankingEntry(
            score: result.score,
            correctAnswers: result.correctAnswers,
            totalQuestions: result.totalQuestions,
            playedAt: result.playedAt,
          ),
        ]..sort((a, b) => b.score.compareTo(a.score)),
        stats: stats,
        unlocked: {
          ...before.unlocked,
          for (final achievement in reached) achievement: result.playedAt,
        },
      ),
    );
    return reached;
  }
}
