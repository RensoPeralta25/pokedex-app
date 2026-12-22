import 'package:flutter/material.dart';

/// Colores con significado fijo, que no dependen del color del tema. Siempre
/// acompañan a un icono o a un texto (RNF-ACC-05).
typedef StatusColors = ({Color background, Color foreground});

const StatusColors successColors = (
  background: Color(0xFFD7F0DC),
  foreground: Color(0xFF1E5631),
);
