import 'dart:math';

import '../../../core/domain/pokemon_id.dart';
import 'trivia_pokemon.dart';
import 'trivia_result.dart';
import 'trivia_rules.dart';

final class TriviaQuestion {
  TriviaQuestion({required this.answer, required List<TriviaPokemon> options})
    : options = List.unmodifiable(options);

  final TriviaPokemon answer;
  final List<TriviaPokemon> options;
}

/// Partida en curso. No conoce widgets, relojes ni red: quien la usa informa
/// el tiempo transcurrido, y por eso las reglas se prueban sin esperar.
final class TriviaGame {
  TriviaGame({
    required List<TriviaPokemon> pool,
    this.rules = const TriviaRules(),
    Random? random,
  }) : _questions = _build(pool, rules, random ?? Random());

  final TriviaRules rules;
  final List<TriviaQuestion> _questions;
  final _answers = <TriviaAnswer>[];
  int _index = 0;
  int _score = 0;

  TriviaQuestion get question => _questions[_index];

  /// Número de la pregunta actual, desde 1.
  int get questionNumber => _index + 1;
  int get totalQuestions => _questions.length;
  int get score => _score;

  /// Respuesta a la pregunta actual; null mientras esté abierta.
  TriviaAnswer? get currentAnswer =>
      _answers.length > _index ? _answers[_index] : null;

  bool get isFinished => _answers.length == _questions.length;

  /// Registra la respuesta. Devuelve false, sin cambiar nada, si la pregunta ya
  /// estaba respondida: un segundo toque no suma ni corrige.
  bool answer(PokemonId selected, {required Duration elapsed}) {
    if (currentAnswer != null) return false;
    if (elapsed >= rules.timeLimit) return expire();

    final correct = selected == question.answer.id;
    return _record(
      TriviaAnswer(
        pokemonId: question.answer.id,
        selectedId: selected,
        points: correct ? rules.pointsFor(elapsed) : 0,
      ),
    );
  }

  /// Se agotó el tiempo: cuenta como fallo.
  bool expire() {
    if (currentAnswer != null) return false;
    return _record(TriviaAnswer(pokemonId: question.answer.id));
  }

  /// Pasa a la siguiente pregunta. False si la actual sigue abierta o era la
  /// última.
  bool next() {
    if (currentAnswer == null || isFinished) return false;
    _index++;
    return true;
  }

  /// Resultado de la partida terminada.
  TriviaResult result({required DateTime playedAt}) {
    if (!isFinished) throw StateError('La partida no ha terminado');
    return TriviaResult(playedAt: playedAt, score: _score, answers: _answers);
  }

  bool _record(TriviaAnswer answer) {
    _answers.add(answer);
    _score += answer.points;
    return true;
  }

  static List<TriviaQuestion> _build(
    List<TriviaPokemon> pool,
    TriviaRules rules,
    Random random,
  ) {
    // Sin repetir ID ni nombre visible: dos opciones iguales serían injustas.
    final byName = {for (final p in pool) p.displayName: p};
    final unique = {for (final p in byName.values) p.id: p}.values.toList();
    if (!rules.canPlay(unique.length)) {
      throw ArgumentError.value(
        unique.length,
        'pool',
        'Se necesitan ${rules.minimumPokemon} Pokémon distintos',
      );
    }

    unique.shuffle(random);
    return [
      for (final answer in unique.take(rules.questions))
        TriviaQuestion(
          answer: answer,
          options: [
            answer,
            ...([...unique]
                  ..remove(answer)
                  ..shuffle(random))
                .take(rules.options - 1),
          ]..shuffle(random),
        ),
    ];
  }
}
