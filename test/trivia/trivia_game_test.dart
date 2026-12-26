import 'dart:math';

import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_game.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_pokemon.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const rules = TriviaRules();

  TriviaGame game({int pool = 30, int seed = 7}) => TriviaGame(
    pool: [for (var id = 1; id <= pool; id++) _pokemon(id)],
    random: Random(seed),
  );

  PokemonId wrong(TriviaGame game) =>
      game.question.options.firstWhere((p) => p != game.question.answer).id;

  test('cada pregunta tiene cuatro nombres distintos y una respuesta', () {
    for (var seed = 0; seed < 50; seed++) {
      final current = game(pool: 10, seed: seed);
      final asked = <PokemonId>{};
      do {
        final question = current.question;
        expect(
          question.options.map((p) => p.displayName).toSet(),
          hasLength(4),
        );
        expect(question.options, contains(question.answer));
        expect(asked.add(question.answer.id), isTrue, reason: 'repetido');
        current.expire();
      } while (current.next());
      expect(asked, hasLength(10));
    }
  });

  test('la puntuación premia la rapidez y un fallo no resta', () {
    final current = game();
    expect(
      current.answer(
        current.question.answer.id,
        elapsed: const Duration(milliseconds: 4200),
      ),
      isTrue,
    );
    // 100 + 10 segundos completos restantes × 5.
    expect(current.score, 150);

    current.next();
    current.answer(wrong(current), elapsed: Duration.zero);
    expect(current.currentAnswer!.isCorrect, isFalse);
    expect(current.score, 150);

    expect(rules.pointsFor(Duration.zero), 175);
    expect(rules.pointsFor(const Duration(milliseconds: 14900)), 100);
  });

  test('una segunda respuesta a la misma pregunta se ignora', () {
    final current = game();
    current.answer(wrong(current), elapsed: Duration.zero);
    expect(
      current.answer(current.question.answer.id, elapsed: Duration.zero),
      isFalse,
    );
    expect(current.expire(), isFalse);
    expect(current.score, 0);
  });

  test('al agotarse el tiempo cuenta como fallo aunque se acierte', () {
    final current = game();
    current.answer(current.question.answer.id, elapsed: rules.timeLimit);
    expect(current.currentAnswer!.timedOut, isTrue);
    expect(current.score, 0);
  });

  test('no avanza sin responder y termina en la última pregunta', () {
    final current = game();
    expect(current.next(), isFalse);
    expect(() => current.result(playedAt: DateTime(2026)), throwsStateError);

    for (var i = 1; i <= rules.questions; i++) {
      expect(current.questionNumber, i);
      expect(current.isFinished, isFalse);
      // Falla la cuarta: la mejor racha son las seis siguientes.
      current.answer(
        i == 4 ? wrong(current) : current.question.answer.id,
        elapsed: const Duration(seconds: 5),
      );
      current.next();
    }
    expect(current.isFinished, isTrue);
    expect(current.next(), isFalse);

    final result = current.result(playedAt: DateTime(2026, 12, 22));
    expect(result.score, 9 * 150);
    expect(result.correctAnswers, 9);
    expect(result.totalQuestions, 10);
    expect(result.bestStreak, 6);
    expect(result.isPerfect, isFalse);
  });

  test('exige el mínimo de Pokémon distintos', () {
    expect(rules.canPlay(9), isFalse);
    expect(rules.canPlay(10), isTrue);
    expect(() => game(pool: 9), throwsArgumentError);
    expect(
      () => TriviaGame(pool: [for (var i = 0; i < 20; i++) _pokemon(1)]),
      throwsArgumentError,
    );
  });

  test('muestra los nombres de PokéAPI sin guiones', () {
    expect(_pokemon(1, 'mr-mime').displayName, 'Mr Mime');
    expect(_pokemon(1, 'pikachu').displayName, 'Pikachu');
  });
}

TriviaPokemon _pokemon(int id, [String? name]) => TriviaPokemon(
  id: PokemonId(id),
  name: name ?? 'pokemon-$id',
  imageUrl: Uri.parse('https://img.test/$id.png'),
);
