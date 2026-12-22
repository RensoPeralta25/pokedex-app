import 'dart:math';

import 'package:dart_final_project/core/data/memory_preferences_store.dart';
import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/features/trivia/data/demo_trivia_progress_repository.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_pokemon.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_progress.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_result.dart';
import 'package:dart_final_project/features/trivia/presentation/trivia_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late _Source source;
  late MemoryPreferencesStore preferences;
  late TriviaProgressRepository progress;
  late bool openedCatalog;

  setUp(() {
    source = _Source(20);
    preferences = MemoryPreferencesStore();
    progress = DemoTriviaProgressRepository();
    openedCatalog = false;
  });

  Future<void> pumpTrivia(WidgetTester tester, {bool active = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TriviaPage(
          source: source,
          progress: progress,
          preferences: preferences,
          active: active,
          onOpenCatalog: () => openedCatalog = true,
          random: Random(3),
          now: () => tester.binding.clock.now(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// El nombre correcto se lee de la imagen, que siempre es la de la respuesta.
  String answerName(WidgetTester tester) {
    final key =
        tester
                .widget(
                  find.byWidgetPredicate((w) => w.key is ValueKey<PokemonId>),
                )
                .key!
            as ValueKey<PokemonId>;
    return 'Pokemon ${key.value}';
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await tester.pump();
  }

  testWidgets('juega una partida completa y muestra el resultado', (
    tester,
  ) async {
    await pumpTrivia(tester);
    await tapText(tester, 'Jugar');

    for (var i = 1; i <= 10; i++) {
      expect(find.text('Pregunta $i de 10'), findsOneWidget);
      expect(find.bySemanticsLabel('Silueta de un Pokémon'), findsOneWidget);
      final name = answerName(tester);
      await tapText(tester, name);
      expect(find.text('¡Correcto! +175 puntos'), findsOneWidget);
      expect(find.text('Es $name'), findsOneWidget);
      await tapText(tester, i == 10 ? 'Ver resultado' : 'Siguiente');
    }

    expect(find.text('1750 puntos'), findsOneWidget);
    expect(find.text('Acertaste 10 de 10'), findsOneWidget);
    expect(find.text('¡Nuevo récord!'), findsOneWidget);
    expect(find.text('Vista perfecta'), findsOneWidget);
    expect(find.text('Veterano'), findsNothing);
    await tapText(tester, 'Jugar otra vez');
    expect(find.text('Pregunta 1 de 10'), findsOneWidget);
    expect(find.text('Puntos: 0'), findsOneWidget);
  });

  testWidgets('guarda la partida al responder la última pregunta', (
    tester,
  ) async {
    await pumpTrivia(tester);
    await tapText(tester, 'Jugar');
    final saved = (progress as DemoTriviaProgressRepository).results;
    for (var i = 1; i <= 10; i++) {
      expect(saved, isEmpty);
      await tapText(tester, answerName(tester));
      if (i < 10) await tapText(tester, 'Siguiente');
    }
    // Aún no se pulsa «Ver resultado».
    expect(saved.single.score, 1750);
  });

  testWidgets('avisa si la partida no se pudo guardar', (tester) async {
    progress = _FailingProgress();
    await pumpTrivia(tester);
    await tapText(tester, 'Jugar');
    for (var i = 1; i <= 10; i++) {
      await tapText(tester, answerName(tester));
      await tapText(tester, i == 10 ? 'Ver resultado' : 'Siguiente');
    }
    expect(find.text('1750 puntos'), findsOneWidget);
    expect(find.text('No se pudo guardar esta partida.'), findsOneWidget);
  });

  testWidgets('muestra ranking y logros, también en inglés', (tester) async {
    await progress.saveResult(
      TriviaResult(
        playedAt: DateTime(2026, 12, 22),
        score: 450,
        answers: [
          TriviaAnswer(pokemonId: PokemonId(1), selectedId: PokemonId(1)),
          TriviaAnswer(pokemonId: PokemonId(2)),
        ],
      ),
    );
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpTrivia(tester);
    await tester.tap(find.byTooltip('Ranking y logros'));
    await tester.pumpAndSettle();
    expect(find.text('450 puntos'), findsOneWidget);
    expect(find.text('1 de 2 aciertos · 22/12/2026'), findsOneWidget);
    expect(find.textContaining('Conseguido el 22/12/2026'), findsOneWidget);
    expect(find.textContaining('Avance: 450 de 1000'), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsNWidgets(5));

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Idioma de la trivia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ranking and achievements'));
    await tester.pumpAndSettle();
    expect(find.text('Pokémon professor'), findsOneWidget);
    expect(find.text('Best games'), findsOneWidget);
  });

  testWidgets('al agotarse el tiempo cierra la pregunta y revela el nombre', (
    tester,
  ) async {
    await pumpTrivia(tester);
    await tapText(tester, 'Jugar');
    final name = answerName(tester);

    await tester.pump(const Duration(seconds: 14));
    expect(find.text('1 s'), findsOneWidget);
    expect(find.text('Se acabó el tiempo'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Se acabó el tiempo'), findsOneWidget);
    expect(find.text('Es $name'), findsOneWidget);

    // Tocar una opción tarde no cambia nada.
    await tapText(tester, name);
    expect(find.text('Puntos: 0'), findsOneWidget);
  });

  testWidgets('dos toques seguidos registran una sola respuesta', (
    tester,
  ) async {
    await pumpTrivia(tester);
    await tapText(tester, 'Jugar');
    final right = find.text(answerName(tester));
    await tester.ensureVisible(right);
    await tester.pump();
    await tester.tap(right);
    await tester.tap(right, warnIfMissed: false);
    await tester.pump();
    expect(find.text('Puntos: 175'), findsOneWidget);
    await tapText(tester, 'Siguiente');
    expect(find.text('Pregunta 2 de 10'), findsOneWidget);
  });

  testWidgets('el tiempo se detiene al cambiar de pestaña', (tester) async {
    await pumpTrivia(tester);
    await tapText(tester, 'Jugar');
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('10 s'), findsOneWidget);

    await pumpTrivia(tester, active: false);
    await tester.pump(const Duration(minutes: 1));
    await pumpTrivia(tester);
    expect(find.text('10 s'), findsOneWidget);
    expect(find.text('Pregunta 1 de 10'), findsOneWidget);
  });

  testWidgets('se juega en inglés y recuerda el idioma', (tester) async {
    await pumpTrivia(tester);
    await tester.tap(find.byTooltip('Idioma de la trivia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Pokémon Trivia'), findsOneWidget);

    await tapText(tester, 'Play');
    expect(find.text('Question 1 of 10'), findsOneWidget);
    final name = answerName(tester);
    await tapText(tester, name);
    expect(find.text('Correct! +175 points'), findsOneWidget);
    expect(find.text('It’s $name'), findsOneWidget);
    await tester.tap(find.byTooltip('Quit game'));
    await tester.pumpAndSettle();
    expect(find.text('Play'), findsOneWidget);

    // Otra sesión.
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpTrivia(tester);
    expect(find.text('Who’s that Pokémon?'), findsOneWidget);
  });

  testWidgets('sin datos suficientes explica qué falta y qué hacer', (
    tester,
  ) async {
    source.count = 4;
    await pumpTrivia(tester);
    expect(
      find.textContaining('Necesitas 10 Pokémon con imagen guardada'),
      findsOneWidget,
    );
    expect(find.textContaining('hay 4.'), findsOneWidget);
    await tester.tap(find.text('Ir al catálogo'));
    expect(openedCatalog, isTrue);

    // Al volver después de descargar, ya se puede jugar.
    await pumpTrivia(tester, active: false);
    source.count = 12;
    await pumpTrivia(tester);
    expect(find.text('Jugar'), findsOneWidget);
  });

  testWidgets('un fallo al leer los datos permite reintentar', (tester) async {
    source.fails = true;
    await pumpTrivia(tester);
    expect(find.text('No se pudo preparar la trivia.'), findsOneWidget);
    source.fails = false;
    await tapText(tester, 'Reintentar');
    await tester.pump();
    expect(find.text('Jugar'), findsOneWidget);
  });

  testWidgets('cabe en una pantalla pequeña con texto al 200 %', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await pumpTrivia(tester);
    await tapText(tester, 'Jugar');
    await tapText(tester, answerName(tester));
    await tapText(tester, 'Siguiente');
    expect(tester.takeException(), isNull);
  });
}

final class _FailingProgress extends Fake implements TriviaProgressRepository {
  @override
  Stream<TriviaProgress> watchProgress() => Stream.error(StateError('disco'));
}

final class _Source implements TriviaPokemonSource {
  _Source(this.count);

  int count;
  bool fails = false;

  @override
  Future<List<TriviaPokemon>> loadPlayable() async {
    if (fails) throw StateError('Base no disponible');
    return [
      for (var id = 1; id <= count; id++)
        TriviaPokemon(
          id: PokemonId(id),
          name: 'pokemon-$id',
          imageUrl: Uri.parse('https://img.test/$id.png'),
        ),
    ];
  }
}
