import 'package:drift/drift.dart';

/// Datos del usuario: ninguna de estas tablas tiene clave foránea hacia el
/// catálogo, así que sincronizarlo no puede cambiarlas (OF-21, PS-11).
@DataClassName('TriviaResultRow')
@TableIndex(name: 'idx_trivia_results_score', columns: {#score, #playedAt})
class TriviaResultsTable extends Table {
  @override
  String get tableName => 'trivia_results';

  IntColumn get id => integer().autoIncrement()();
  // ignore: recursive_getters
  IntColumn get score => integer().check(score.isBiggerOrEqualValue(0))();
  IntColumn get correctAnswers => integer()();
  IntColumn get totalQuestions => integer()();
  IntColumn get bestStreak => integer()();
  DateTimeColumn get playedAt => dateTime()();
}

@DataClassName('TriviaAnswerRow')
class TriviaAnswersTable extends Table {
  @override
  String get tableName => 'trivia_answers';

  IntColumn get triviaResultId => integer().references(
    TriviaResultsTable,
    #id,
    onDelete: KeyAction.cascade,
  )();

  /// Orden de la pregunta en la partida, desde 1.
  IntColumn get position => integer()();
  IntColumn get pokemonId => integer()();

  /// Null si se agotó el tiempo.
  IntColumn get selectedId => integer().nullable()();
  BoolColumn get correct => boolean()();

  @override
  Set<Column> get primaryKey => {triviaResultId, position};
}

@DataClassName('TriviaAchievementRow')
class TriviaAchievementsTable extends Table {
  @override
  String get tableName => 'trivia_achievements';

  /// Nombre del logro en el dominio.
  TextColumn get key => text()();
  DateTimeColumn get unlockedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}
