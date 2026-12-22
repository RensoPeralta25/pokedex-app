import 'dart:io';

import 'package:dart_final_project/core/database/app_database.dart';
import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/features/catalog/data/local/drift_catalog_local_store.dart';
import 'package:dart_final_project/features/catalog/domain/pokemon_summary.dart';
import 'package:dart_final_project/features/trivia/data/local/drift_trivia_progress_repository.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_progress.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_result.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late DriftTriviaProgressRepository repository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    repository = DriftTriviaProgressRepository(db);
  });

  test('sin partidas el progreso está vacío', () async {
    final progress = await repository.watchProgress().first;
    expect(progress.ranking, isEmpty);
    expect(progress.unlocked, isEmpty);
    expect(progress.stats.games, 0);
    expect(progress.stats.bestScore, 0);
  });

  test('guarda la partida con sus respuestas y desbloquea logros', () async {
    final unlocked = await repository.saveResult(_result(hits: 6, score: 600));
    expect(unlocked, [TriviaAchievement.firstGame, TriviaAchievement.streak]);

    final answers = await db.select(db.triviaAnswersTable).get();
    expect(answers, hasLength(10));
    expect(answers.first.correct, isTrue);
    expect(answers.last.correct, isFalse);
    expect(answers.last.selectedId, null);

    // Repetir la hazaña no vuelve a anunciar el logro ni cambia su fecha.
    final first = (await repository.watchProgress().first).unlocked;
    expect(
      await repository.saveResult(_result(hits: 6, score: 600, day: 20)),
      isEmpty,
    );
    expect((await repository.watchProgress().first).unlocked, first);
  });

  test('cada logro se desbloquea exactamente en su umbral', () async {
    expect(await repository.saveResult(_result(hits: 4, score: 999)), [
      TriviaAchievement.firstGame,
    ]);
    expect(await repository.saveResult(_result(hits: 10, score: 1000)), [
      TriviaAchievement.streak,
      TriviaAchievement.highScore,
      TriviaAchievement.perfectGame,
    ]);
    // 14 aciertos hasta aquí; seis partidas de 5 llegan a 44.
    for (var i = 0; i < 6; i++) {
      expect(await repository.saveResult(_result(hits: 5, score: 1)), isEmpty);
    }
    expect(await repository.saveResult(_result(hits: 5, score: 1)), isEmpty);
    // Décima partida y aciertos 50.
    expect(await repository.saveResult(_result(hits: 1, score: 1)), [
      TriviaAchievement.veteran,
      TriviaAchievement.expert,
    ]);
  });

  test('el ranking muestra las diez mejores, primero la más antigua', () async {
    for (var i = 1; i <= 12; i++) {
      await repository.saveResult(_result(hits: 1, score: i * 10));
    }
    await repository.saveResult(_result(hits: 1, score: 120, day: 1));
    final ranking = (await repository.watchProgress().first).ranking;
    expect(ranking, hasLength(10));
    expect(ranking.map((e) => e.score).take(3), [120, 120, 110]);
    expect(ranking.first.playedAt.day, 1);
  });

  test('un fallo al guardar no deja una partida a medias', () async {
    await expectLater(
      repository.saveResult(_result(hits: 1, score: -1)),
      throwsA(isA<SqliteException>()),
    );
    expect(await db.select(db.triviaResultsTable).get(), isEmpty);
    expect(await db.select(db.triviaAnswersTable).get(), isEmpty);
  });

  test('sobrevive al reinicio y a la actualización del catálogo', () async {
    final directory = await Directory.systemTemp.createTemp('pokedex_trivia_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/pokedex.sqlite');

    final first = AppDatabase(NativeDatabase(file));
    await DriftTriviaProgressRepository(first)
        .saveResult(_result(hits: 10, score: 1200));
    await first.close();

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    await DriftCatalogLocalStore(reopened).upsertPage(
      items: [PokemonSummary(id: PokemonId(1), name: 'bulbasaur')],
      nextOffset: null,
      updatedAt: DateTime.utc(2026, 12, 22),
    );
    final progress = await DriftTriviaProgressRepository(reopened)
        .watchProgress()
        .first;
    expect(progress.ranking.single.score, 1200);
    expect(progress.unlocked, hasLength(4));
  });
}

TriviaResult _result({required int hits, required int score, int day = 15}) =>
    TriviaResult(
      playedAt: DateTime.utc(2026, 12, day),
      score: score,
      answers: [
        for (var id = 1; id <= 10; id++)
          TriviaAnswer(
            pokemonId: PokemonId(id),
            selectedId: id <= hits ? PokemonId(id) : null,
          ),
      ],
    );
