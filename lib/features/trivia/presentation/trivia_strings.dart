import '../domain/trivia_progress.dart';
import '../domain/trivia_rules.dart';

/// Idioma de la trivia (RF-TRV-06). El resto de la aplicación está en español.
enum TriviaLanguage {
  es('Español'),
  en('English');

  const TriviaLanguage(this.label);

  final String label;

  static const preferenceKey = 'trivia_language';
}

/// Todos los textos de la trivia. Al ser una clase con campos obligatorios, un
/// texto sin traducir no compila.
final class TriviaStrings {
  const TriviaStrings._({
    required this.title,
    required this.language,
    required this.question,
    required this.intro,
    required this.play,
    required this.playAgain,
    required this.quit,
    required this.loading,
    required this.loadError,
    required this.retry,
    required this.openCatalog,
    required this.silhouette,
    required this.next,
    required this.seeResult,
    required this.correct,
    required this.wrong,
    required this.timeUp,
    required this.points,
    required this.rules,
    required this.notEnough,
    required this.progress,
    required this.score,
    required this.secondsLeft,
    required this.answerWas,
    required this.finalScore,
    required this.summary,
    required this.progressTitle,
    required this.progressError,
    required this.ranking,
    required this.emptyRanking,
    required this.achievements,
    required this.newAchievements,
    required this.newRecord,
    required this.saveFailed,
    required this.hits,
    required this.pending,
    required this.unlockedOn,
    required this.achievement,
  });

  static TriviaStrings of(TriviaLanguage language) => switch (language) {
    TriviaLanguage.es => _es,
    TriviaLanguage.en => _en,
  };

  final String title;
  final String language;
  final String question;
  final String intro;
  final String play;
  final String playAgain;
  final String quit;
  final String loading;
  final String loadError;
  final String retry;
  final String openCatalog;
  final String silhouette;
  final String next;
  final String seeResult;
  final String correct;
  final String wrong;
  final String timeUp;
  final String Function(int points) points;
  final String Function(TriviaRules rules) rules;
  final String Function(int available, int required) notEnough;
  final String Function(int current, int total) progress;
  final String Function(int score) score;
  final String Function(int seconds) secondsLeft;
  final String Function(String name) answerWas;
  final String Function(int score) finalScore;
  final String Function(int correct, int total) summary;
  final String progressTitle;
  final String progressError;
  final String ranking;
  final String emptyRanking;
  final String achievements;
  final String newAchievements;
  final String newRecord;
  final String saveFailed;
  final String Function(int correct, int total) hits;
  final String Function(int current, int target) pending;
  final String Function(String date) unlockedOn;

  /// Nombre del logro y qué hay que hacer para conseguirlo.
  final (String, String) Function(TriviaAchievement achievement) achievement;

  static final _es = TriviaStrings._(
    title: 'Trivia Pokémon',
    language: 'Idioma de la trivia',
    question: '¿Quién es este Pokémon?',
    intro: 'Reconoce al Pokémon por su silueta.',
    play: 'Jugar',
    playAgain: 'Jugar otra vez',
    quit: 'Abandonar partida',
    loading: 'Preparando la trivia',
    loadError: 'No se pudo preparar la trivia.',
    retry: 'Reintentar',
    openCatalog: 'Ir al catálogo',
    silhouette: 'Silueta de un Pokémon',
    next: 'Siguiente',
    seeResult: 'Ver resultado',
    correct: '¡Correcto!',
    wrong: 'Incorrecto',
    timeUp: 'Se acabó el tiempo',
    points: (points) => '+$points puntos',
    rules: (rules) =>
        '${rules.questions} preguntas · ${rules.timeLimit.inSeconds} segundos '
        'cada una. Ganas ${rules.pointsPerHit} puntos por acierto y más si '
        'respondes rápido. Funciona sin conexión.',
    notEnough: (available, required) =>
        'Necesitas $required Pokémon con imagen guardada para jugar y hay '
        '$available. Abre el catálogo con conexión para descargarlos.',
    progress: (current, total) => 'Pregunta $current de $total',
    score: (score) => 'Puntos: $score',
    secondsLeft: (seconds) =>
        seconds == 1 ? 'Queda 1 segundo' : 'Quedan $seconds segundos',
    answerWas: (name) => 'Es $name',
    finalScore: (score) => '$score puntos',
    summary: (correct, total) => 'Acertaste $correct de $total',
    progressTitle: 'Ranking y logros',
    progressError: 'No se pudo leer tu progreso.',
    ranking: 'Mejores partidas',
    emptyRanking: 'Todavía no has terminado ninguna partida.',
    achievements: 'Logros',
    newAchievements: 'Logros nuevos',
    newRecord: '¡Nuevo récord!',
    saveFailed: 'No se pudo guardar esta partida.',
    hits: (correct, total) => '$correct de $total aciertos',
    pending: (current, target) => 'Avance: $current de $target',
    unlockedOn: (date) => 'Conseguido el $date',
    achievement: (achievement) => switch (achievement) {
      TriviaAchievement.firstGame => (
        'Primer encuentro',
        'Termina tu primera partida.',
      ),
      TriviaAchievement.streak => (
        'En racha',
        'Acierta ${achievement.target} seguidas en una partida.',
      ),
      TriviaAchievement.highScore => (
        'Entrenador veloz',
        'Consigue ${achievement.target} puntos en una partida.',
      ),
      TriviaAchievement.perfectGame => (
        'Vista perfecta',
        'Termina una partida sin fallar.',
      ),
      TriviaAchievement.veteran => (
        'Veterano',
        'Termina ${achievement.target} partidas.',
      ),
      TriviaAchievement.expert => (
        'Profesor Pokémon',
        'Acierta ${achievement.target} Pokémon en total.',
      ),
    },
  );

  static final _en = TriviaStrings._(
    title: 'Pokémon Trivia',
    language: 'Trivia language',
    question: 'Who’s that Pokémon?',
    intro: 'Recognize the Pokémon by its silhouette.',
    play: 'Play',
    playAgain: 'Play again',
    quit: 'Quit game',
    loading: 'Getting the trivia ready',
    loadError: 'The trivia could not be loaded.',
    retry: 'Try again',
    openCatalog: 'Go to the catalog',
    silhouette: 'Silhouette of a Pokémon',
    next: 'Next',
    seeResult: 'See result',
    correct: 'Correct!',
    wrong: 'Wrong',
    timeUp: 'Time’s up',
    points: (points) => '+$points points',
    rules: (rules) =>
        '${rules.questions} questions · ${rules.timeLimit.inSeconds} seconds '
        'each. You get ${rules.pointsPerHit} points per correct answer, and '
        'more if you answer fast. Works offline.',
    notEnough: (available, required) =>
        'You need $required Pokémon with a saved image to play and there are '
        '$available. Open the catalog while online to download them.',
    progress: (current, total) => 'Question $current of $total',
    score: (score) => 'Points: $score',
    secondsLeft: (seconds) =>
        seconds == 1 ? '1 second left' : '$seconds seconds left',
    answerWas: (name) => 'It’s $name',
    finalScore: (score) => '$score points',
    summary: (correct, total) => 'You got $correct of $total right',
    progressTitle: 'Ranking and achievements',
    progressError: 'Your progress could not be read.',
    ranking: 'Best games',
    emptyRanking: 'You haven’t finished a game yet.',
    achievements: 'Achievements',
    newAchievements: 'New achievements',
    newRecord: 'New record!',
    saveFailed: 'This game could not be saved.',
    hits: (correct, total) => '$correct of $total right',
    pending: (current, target) => 'Progress: $current of $target',
    unlockedOn: (date) => 'Unlocked on $date',
    achievement: (achievement) => switch (achievement) {
      TriviaAchievement.firstGame => (
        'First encounter',
        'Finish your first game.',
      ),
      TriviaAchievement.streak => (
        'On a roll',
        'Get ${achievement.target} in a row in one game.',
      ),
      TriviaAchievement.highScore => (
        'Speedy trainer',
        'Score ${achievement.target} points in one game.',
      ),
      TriviaAchievement.perfectGame => (
        'Perfect sight',
        'Finish a game without a miss.',
      ),
      TriviaAchievement.veteran => (
        'Veteran',
        'Finish ${achievement.target} games.',
      ),
      TriviaAchievement.expert => (
        'Pokémon professor',
        'Recognize ${achievement.target} Pokémon in total.',
      ),
    },
  );
}
