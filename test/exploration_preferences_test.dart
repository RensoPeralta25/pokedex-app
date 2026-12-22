import 'dart:io';

import 'package:dart_final_project/core/data/drift_preferences_store.dart';
import 'package:dart_final_project/core/data/memory_preferences_store.dart';
import 'package:dart_final_project/core/database/app_database.dart';
import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/features/catalog/data/demo_catalog_repository.dart';
import 'package:dart_final_project/features/catalog/data/local/drift_catalog_local_store.dart';
import 'package:dart_final_project/features/catalog/data/stored_exploration_preferences.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_query.dart';
import 'package:dart_final_project/features/catalog/domain/pokemon_summary.dart';
import 'package:dart_final_project/features/catalog/presentation/catalog_page.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  const query = CatalogQuery(
    search: 'saur',
    types: {'grass', 'poison'},
    generation: 1,
    sort: CatalogSort.statTotal,
    descending: true,
  );

  test('sobrevive al cierre de la app y a la sincronización', () async {
    final directory = await Directory.systemTemp.createTemp('pokedex_prefs_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/pokedex.sqlite');

    final first = AppDatabase(NativeDatabase(file));
    await StoredExplorationPreferences(DriftPreferencesStore(first))
        .save(query);
    await DriftCatalogLocalStore(first).upsertPage(
      items: [PokemonSummary(id: PokemonId(1), name: 'bulbasaur')],
      nextOffset: null,
      updatedAt: DateTime.utc(2026, 12, 22),
    );
    await first.close();

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    final preferences = StoredExplorationPreferences(
      DriftPreferencesStore(reopened),
    );
    expect(await preferences.load(), query);

    await preferences.save(const CatalogQuery());
    expect(await reopened.select(reopened.preferencesTable).get(), isEmpty);
    expect(await preferences.load(), const CatalogQuery());
  });

  test('una preferencia ilegible vuelve a los valores iniciales', () async {
    Future<CatalogQuery> load(String stored) => StoredExplorationPreferences(
      MemoryPreferencesStore({StoredExplorationPreferences.key: stored}),
    ).load();

    expect(await load('no es json'), const CatalogQuery());
    expect(await load('[]'), const CatalogQuery());
    // Un campo desconocido no arrastra a los demás.
    expect(
      await load('{"search":"pika","sort":"peso","generation":-3}'),
      const CatalogQuery(search: 'pika'),
    );
  });

  testWidgets('la pantalla restaura, guarda y restablece la búsqueda', (
    tester,
  ) async {
    final store = MemoryPreferencesStore();
    final preferences = StoredExplorationPreferences(store);
    await preferences.save(const CatalogQuery(search: 'char'));

    await tester.pumpWidget(
      MaterialApp(
        home: CatalogPage(
          repository: DemoCatalogRepository(),
          preferences: preferences,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Charmander'), findsOneWidget);
    expect(find.text('Bulbasaur'), findsNothing);
    expect(find.widgetWithText(TextField, 'char'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bulba');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect((await preferences.load()).search, 'bulba');

    await tester.tap(find.text('Restablecer'));
    await tester.pumpAndSettle();
    expect(find.text('Charmander'), findsOneWidget);
    expect(find.text('Bulbasaur'), findsOneWidget);
    expect(store.values, isEmpty);
  });
}
