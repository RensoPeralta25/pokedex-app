import 'dart:async';

import 'package:flutter/material.dart';

import '../features/catalog/domain/catalog_sync_trigger.dart';
import '../features/catalog/presentation/catalog_page.dart';
import '../features/favorites/presentation/favorites_page.dart';
import '../features/settings/presentation/theme_menu_button.dart';
import '../features/trivia/presentation/trivia_page.dart';
import 'app_dependencies.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _triviaTab = 2;

  int _selectedIndex = 0;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // El temporizador periódico no avanza mientras el sistema suspende la
    // aplicación: al volver al primer plano se revisa la vigencia del catálogo.
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(
        widget.dependencies.catalogSync.requestQuietly(
          CatalogSyncTrigger.appResumed,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _selectedIndex,
      children: [
        CatalogPage(
          repository: widget.dependencies.catalog,
          connectivity: widget.dependencies.connectivity,
          sync: widget.dependencies.catalogSync,
          preferences: widget.dependencies.exploration,
          actions: [ThemeMenuButton(controller: widget.dependencies.theme)],
        ),
        FavoritesPage(repository: widget.dependencies.favorites),
        TriviaPage(
          source: widget.dependencies.trivia,
          progress: widget.dependencies.triviaProgress,
          preferences: widget.dependencies.preferences,
          active: _selectedIndex == _triviaTab,
          onOpenCatalog: () => setState(() => _selectedIndex = 0),
        ),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _selectedIndex,
      onDestinationSelected: (index) => setState(() => _selectedIndex = index),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.catching_pokemon),
          label: 'Catálogo',
        ),
        NavigationDestination(
          icon: Icon(Icons.favorite_border),
          label: 'Favoritos',
        ),
        NavigationDestination(icon: Icon(Icons.quiz_outlined), label: 'Trivia'),
      ],
    ),
  );
}
