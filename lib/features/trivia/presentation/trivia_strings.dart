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
  );
}
