import 'dart:async';

import 'package:flutter/material.dart';

import 'app/app_dependencies.dart';
import 'app/pokedex_app.dart';

void main() {
  final dependencies = AppDependencies.production();
  // Arranca los disparadores automáticos antes de la primera pantalla: la
  // descarga inicial no espera a que el catálogo se construya.
  dependencies.catalogSync.start();
  unawaited(dependencies.theme.restore());
  runApp(PokedexApp(dependencies: dependencies));
}
