import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../domain/trivia_progress.dart';
import '../../domain/trivia_result.dart';

final class DriftTriviaProgressRepository implements TriviaProgressRepository {
  DriftTriviaProgressRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<TriviaProgress> watchProgress() => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {_db.triviaResultsTable, _db.triviaAchievementsTable},
      )
      .watch()
      .asyncMap((_) => _db.transaction(_readProgress));

  @override
  Future<List<TriviaAchievement>> saveResult(TriviaResult result) =>
      _db.transaction(() async {
        final id = await _db
            .into(_db.triviaResultsTable)
            .insert(
              TriviaResultsTableCompanion.insert(
                score: result.score,
                correctAnswers: result.correctAnswers,
                totalQuestions: result.totalQuestions,
                bestStreak: result.bestStreak,
                playedAt: result.playedAt.toUtc(),
              ),
            );
        await _db.batch(
          (batch) => batch.insertAll(_db.triviaAnswersTable, [
            for (final (index, answer) in result.answers.indexed)
              TriviaAnswersTableCompanion.insert(
                triviaResultId: id,
                position: index + 1,
                pokemonId: answer.pokemonId.value,
                selectedId: Value(answer.selectedId?.value),
                correct: answer.isCorrect,
              ),
          ]),
        );

        final stats = await _readStats();
        final unlocked = await _readUnlocked();
        final reached = [
          for (final achievement in TriviaAchievement.values)
            if (!unlocked.containsKey(achievement) &&
                achievement.isReached(stats))
              achievement,
        ];
        await _db.batch(
          (batch) => batch.insertAll(_db.triviaAchievementsTable, [
            for (final achievement in reached)
              TriviaAchievementsTableCompanion.insert(
                key: achievement.name,
                unlockedAt: result.playedAt.toUtc(),
              ),
          ]),
        );
        return reached;
      });

  Future<TriviaProgress> _readProgress() async {
    final rows =
        await (_db.select(_db.triviaResultsTable)
              ..orderBy([
                (row) => OrderingTerm.desc(row.score),
                // Con igual puntuación va primero quien la logró antes.
                (row) => OrderingTerm.asc(row.playedAt),
              ])
              ..limit(TriviaProgressRepository.rankingSize))
            .get();
    return TriviaProgress(
      ranking: [
        for (final row in rows)
          RankingEntry(
            score: row.score,
            correctAnswers: row.correctAnswers,
            totalQuestions: row.totalQuestions,
            playedAt: row.playedAt.toUtc(),
          ),
      ],
      stats: await _readStats(),
      unlocked: await _readUnlocked(),
    );
  }

  Future<TriviaStats> _readStats() async {
    final table = _db.triviaResultsTable;
    final games = table.id.count();
    final correct = table.correctAnswers.sum();
    final score = table.score.max();
    final streak = table.bestStreak.max();
    final perfect = table.id.count(
      filter: table.correctAnswers.equalsExp(table.totalQuestions),
    );
    final row = await (_db.selectOnly(
      table,
    )..addColumns([games, correct, score, streak, perfect])).getSingle();
    return TriviaStats(
      games: row.read(games) ?? 0,
      correctAnswers: row.read(correct) ?? 0,
      bestScore: row.read(score) ?? 0,
      bestStreak: row.read(streak) ?? 0,
      perfectGames: row.read(perfect) ?? 0,
    );
  }

  Future<Map<TriviaAchievement, DateTime>> _readUnlocked() async {
    final names = TriviaAchievement.values.asNameMap();
    return {
      for (final row in await _db.select(_db.triviaAchievementsTable).get())
        // Un logro que esta versión no conoce se omite.
        ?names[row.key]: row.unlockedAt.toUtc(),
    };
  }
}
