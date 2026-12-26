import 'package:flutter/material.dart';

import 'app_dependencies.dart';
import 'app_shell.dart';
import 'app_theme.dart';
import 'connectivity_indicator.dart';

class PokedexApp extends StatelessWidget {
  const PokedexApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: dependencies.theme,
    builder: (context, preference, _) => MaterialApp(
      title: 'Pokédex',
      debugShowCheckedModeBanner: false,
      theme: pokedexTheme(Brightness.light),
      darkTheme: pokedexTheme(Brightness.dark),
      themeMode: themeModeOf(preference),
      // Orden invertido: el indicador se pinta después de las rutas porque su
      // BlockSemantics ocultaría a TalkBack lo pintado antes.
      builder: (context, child) => Column(
        verticalDirection: VerticalDirection.up,
        children: [
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: child!,
            ),
          ),
          ConnectivityIndicator(
            connectivity: dependencies.connectivity,
            syncActivity: dependencies.syncActivity,
            catalog: dependencies.catalog,
          ),
        ],
      ),
      home: AppShell(dependencies: dependencies),
    ),
  );
}
