import 'package:dart_final_project/app/app_dependencies.dart';
import 'package:dart_final_project/app/connectivity_indicator.dart';
import 'package:dart_final_project/app/pokedex_app.dart';
import 'package:dart_final_project/core/data/demo_connectivity_service.dart';
import 'package:dart_final_project/core/data/memory_preferences_store.dart';
import 'package:dart_final_project/core/domain/preferences_store.dart';
import 'package:dart_final_project/core/presentation/status_colors.dart';
import 'package:dart_final_project/features/catalog/data/demo_catalog_repository.dart';
import 'package:dart_final_project/features/favorites/data/demo_favorites_repository.dart';
import 'package:dart_final_project/features/settings/data/stored_theme_preference.dart';
import 'package:dart_final_project/features/settings/domain/theme_preference.dart';
import 'package:dart_final_project/features/settings/presentation/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late MemoryPreferencesStore store;
  setUp(() => store = MemoryPreferencesStore());

  Future<void> pumpApp(WidgetTester tester) async {
    final dependencies = AppDependencies(
      catalog: DemoCatalogRepository(),
      favorites: DemoFavoritesRepository(),
      connectivity: DemoConnectivityService(),
      preferences: store,
    );
    await dependencies.theme.restore();
    await tester.pumpWidget(PokedexApp(dependencies: dependencies));
    await tester.pumpAndSettle();
  }

  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(NavigationBar))).brightness;

  testWidgets('elige un tema, lo aplica a toda la app y lo recuerda', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(brightness(tester), Brightness.light);

    await tester.tap(find.byTooltip('Cambiar tema'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tema oscuro'));
    await tester.pumpAndSettle();
    expect(brightness(tester), Brightness.dark);
    final indicator = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(ConnectivityIndicator),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(indicator.color, StatusColor.neutral.darkBackground);

    // Otra sesión.
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpApp(tester);
    expect(brightness(tester), Brightness.dark);
  });

  testWidgets('por defecto sigue el tema del sistema', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(tester);
    expect(brightness(tester), Brightness.dark);
  });

  test('una preferencia ilegible o desconocida usa el del sistema', () async {
    store.values[StoredThemePreference.key] = 'sepia';
    expect(await StoredThemePreference(store).load(), ThemePreference.system);
    expect(
      await StoredThemePreference(_BrokenStore()).load(),
      ThemePreference.system,
    );
  });

  test('elegir un tema mientras se lee el guardado no se deshace', () async {
    store.values[StoredThemePreference.key] = 'light';
    final controller = ThemeController(StoredThemePreference(store));
    addTearDown(controller.dispose);
    final restoring = controller.restore();
    controller.select(ThemePreference.dark);
    await restoring;
    expect(controller.value, ThemePreference.dark);
  });

  test('los colores de estado contrastan 4.5:1 en ambos temas', () {
    double contrast(Color a, Color b) {
      final (la, lb) = (a.computeLuminance(), b.computeLuminance());
      final (light, dark) = la > lb ? (la, lb) : (lb, la);
      return (light + 0.05) / (dark + 0.05);
    }

    for (final color in StatusColor.values) {
      for (final brightness in Brightness.values) {
        expect(
          contrast(color.foreground(brightness), color.background(brightness)),
          greaterThanOrEqualTo(4.5),
          reason: '$color $brightness',
        );
      }
    }
  });
}

final class _BrokenStore extends Fake implements PreferencesStore {
  @override
  Future<String?> read(String key) async => throw StateError('disco');
}
