import 'dart:async';

import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_query.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_repository.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_snapshot.dart';
import 'package:dart_final_project/features/catalog/domain/pokemon_summary.dart';
import 'package:dart_final_project/features/catalog/presentation/catalog_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late _SearchRepository repository;

  Future<void> pumpPage(WidgetTester tester) async {
    repository = _SearchRepository();
    await tester.pumpWidget(
      MaterialApp(home: CatalogPage(repository: repository)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('espera 400 ms tras la última tecla antes de buscar', (
    tester,
  ) async {
    await pumpPage(tester);
    expect(repository.queries, [const CatalogQuery()]);

    final field = find.byType(TextField);
    await tester.enterText(field, 'p');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(field, 'pika');
    await tester.pump(const Duration(milliseconds: 399));
    expect(repository.queries, hasLength(1));

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(repository.queries.last, const CatalogQuery(search: 'pika'));
    expect(find.text('pikachu'), findsOneWidget);
    expect(find.text('bulbasaur'), findsNothing);
    expect(find.text('1 de 2 Pokémon descargados'), findsOneWidget);
  });

  testWidgets('filtra por tipo y generación, y ordena desde la hoja', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpPage(tester);

    await tester.tap(find.byTooltip('Filtrar y ordenar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Planta'));
    await tester.tap(find.widgetWithText(ChoiceChip, '1 · Kanto'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Total de estadísticas'));
    await tester.pumpAndSettle();
    expect(
      repository.queries.last,
      const CatalogQuery(
        types: {'grass'},
        generation: 1,
        sort: CatalogSort.statTotal,
        descending: true,
      ),
    );

    // Con dos tipos elegidos no se puede agregar un tercero.
    await tester.tap(find.widgetWithText(FilterChip, 'Veneno'));
    await tester.pumpAndSettle();
    final fire = find.widgetWithText(FilterChip, 'Fuego');
    expect(tester.widget<FilterChip>(fire).onSelected, isNull);

    await tester.tap(find.text('Ver resultados'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quitar Veneno'));
    await tester.pumpAndSettle();
    expect(repository.queries.last.types, {'grass'});

    await tester.tap(find.text('Restablecer'));
    await tester.pumpAndSettle();
    expect(repository.queries.last, const CatalogQuery());
  });

  testWidgets('sin resultados explica por qué y permite quitar filtros', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.enterText(find.byType(TextField), 'mewtwo');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Ningún Pokémon descargado coincide.'), findsOneWidget);
    expect(find.textContaining('El catálogo está incompleto'), findsOneWidget);

    await tester.tap(find.text('Quitar búsqueda y filtros'));
    await tester.pumpAndSettle();
    expect(find.text('bulbasaur'), findsOneWidget);
    expect(find.text('mewtwo'), findsNothing);
  });

  testWidgets('avisa que el catálogo es parcial y lo descarga completo', (
    tester,
  ) async {
    await pumpPage(tester);
    expect(
      find.text('Catálogo parcial: 2 Pokémon descargados.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Descargar todo'));
    await tester.pump();
    expect(find.text('Descargando catálogo… 2 Pokémon'), findsOneWidget);
    expect(repository.downloads, 1);

    repository.finishDownload();
    await tester.pumpAndSettle();
    expect(find.textContaining('Catálogo parcial'), findsNothing);
    expect(find.text('Cargar más'), findsNothing);
  });
}

final class _SearchRepository extends Fake implements CatalogRepository {
  final queries = <CatalogQuery>[];
  final _changes = StreamController<void>.broadcast();
  final _download = Completer<void>();
  bool _complete = false;
  int downloads = 0;

  static final _all = [
    PokemonSummary(id: PokemonId(1), name: 'bulbasaur', types: ['grass']),
    PokemonSummary(id: PokemonId(25), name: 'pikachu', types: ['electric']),
  ];

  @override
  Stream<CatalogSnapshot> watchCatalog([
    CatalogQuery query = const CatalogQuery(),
  ]) async* {
    queries.add(query);
    CatalogSnapshot read() => CatalogSnapshot(
      items: [
        for (final pokemon in _all)
          if (pokemon.name.contains(query.search)) pokemon,
      ],
      localCount: _all.length,
      hasMore: !_complete,
    );
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  @override
  Future<void> refresh() async {}

  @override
  Future<void> loadRemaining() {
    downloads++;
    return _download.future;
  }

  void finishDownload() {
    _complete = true;
    _changes.add(null);
    _download.complete();
  }
}
