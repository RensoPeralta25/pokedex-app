import 'package:dart_final_project/app/app_dependencies.dart';
import 'package:dart_final_project/app/pokedex_app.dart';
import 'package:dart_final_project/core/data/demo_connectivity_service.dart';
import 'package:dart_final_project/core/domain/connectivity_service.dart';
import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/features/catalog/data/demo_catalog_repository.dart';
import 'package:dart_final_project/features/favorites/data/demo_favorites_repository.dart';
import 'package:dart_final_project/features/settings/domain/theme_preference.dart';
import 'package:dart_final_project/features/trivia/domain/trivia_pokemon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// RNF-ACC-01 a RNF-ACC-04 en cada pantalla, con los dos temas.
void main() {
  late DemoConnectivityService connectivity;

  setUp(() {
    // La caché de imágenes busca su carpeta; aquí no hay imágenes que leer.
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => '.dart_tool/test_images',
        );
  });

  Future<void> pumpApp(WidgetTester tester, ThemePreference theme) async {
    connectivity = DemoConnectivityService(ConnectivityStatus.online);
    final dependencies = AppDependencies(
      catalog: DemoCatalogRepository(),
      favorites: DemoFavoritesRepository(),
      connectivity: connectivity,
      trivia: _Source(),
    );
    dependencies.theme.select(theme);
    await tester.pumpWidget(PokedexApp(dependencies: dependencies));
    await tester.pumpAndSettle();
  }

  Future<void> openTab(WidgetTester tester, String name) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(name),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    // La lista construye solo lo que está cerca de la pantalla.
    for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -100));
      await tester.pump();
    }
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Recorre las pantallas y ejecuta [check] en cada una.
  Future<void> visitScreens(
    WidgetTester tester,
    Future<void> Function(String screen) check,
  ) async {
    await check('catálogo');
    for (final status in [
      ConnectivityStatus.offline,
      ConnectivityStatus.serviceUnavailable,
      ConnectivityStatus.unknown,
      ConnectivityStatus.online,
    ]) {
      connectivity.set(status);
      await tester.pumpAndSettle();
      await check('indicador: $status');
    }

    await tapVisible(tester, find.byTooltip('Filtrar y ordenar'));
    await tester.pumpAndSettle();
    await check('hoja de filtros');
    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Nombre'));
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Planta'));
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Veneno'));
    await tester.pumpAndSettle();
    await check('hoja de filtros con dos tipos');
    await tapVisible(tester, find.text('Ver resultados'));
    await tester.pumpAndSettle();
    await check('catálogo filtrado');
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await check('sin resultados');
    await tapVisible(tester, find.text('Quitar búsqueda y filtros'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1000));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Bulbasaur'));
    await tester.pumpAndSettle();
    await check('detalle');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openTab(tester, 'Favoritos');
    await check('favoritos');

    await openTab(tester, 'Trivia');
    await check('trivia: inicio');
    await tapVisible(tester, find.text('Jugar'));
    await check('trivia: pregunta');
    await tapVisible(tester, find.byType(OutlinedButton).first);
    await check('trivia: respuesta');
    await tapVisible(tester, find.text('Siguiente'));
    for (var i = 2; i <= 10; i++) {
      await tapVisible(tester, find.byType(OutlinedButton).last);
      await tapVisible(
        tester,
        find.text(i == 10 ? 'Ver resultado' : 'Siguiente'),
      );
    }
    await check('trivia: resultado');
    await tapVisible(tester, find.byTooltip('Ranking y logros'));
    await tester.pumpAndSettle();
    await check('ranking y logros');

    // La caché de imágenes programa su limpieza unos segundos después.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
  }

  for (final theme in [ThemePreference.light, ThemePreference.dark]) {
    testWidgets('contraste, 48 dp y etiquetas con tema ${theme.name}', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, theme);
      final problems = <String>[];
      await visitScreens(tester, (screen) async {
        for (final guideline in [
          textContrastGuideline,
          androidTapTargetGuideline,
          labeledTapTargetGuideline,
        ]) {
          final result = await guideline.evaluate(tester);
          if (!result.passed) {
            problems.add('$screen: ${guideline.description}\n${result.reason}');
          }
        }
      });
      expect(problems, isEmpty, reason: problems.join('\n\n'));
      semantics.dispose();
    });
  }

  testWidgets('cada tarjeta es un solo botón con toda su información', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, ThemePreference.light);
    expect(
      tester.getSemantics(find.text('Bulbasaur')),
      isSemantics(
        label: '#001\nBulbasaur\nPlanta · Veneno',
        isButton: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('se usa completa con texto al 200 % en una pantalla pequeña', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(360, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await pumpApp(tester, ThemePreference.light);
    await visitScreens(tester, (screen) async {
      expect(tester.takeException(), isNull, reason: screen);
    });
  });
}

final class _Source implements TriviaPokemonSource {
  @override
  Future<List<TriviaPokemon>> loadPlayable() async => [
    for (var id = 1; id <= 12; id++)
      TriviaPokemon(
        id: PokemonId(id),
        name: 'pokemon-$id',
        imageUrl: Uri.parse('https://img.test/$id.png'),
      ),
  ];
}
