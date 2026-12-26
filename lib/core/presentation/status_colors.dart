import 'package:flutter/material.dart';

/// Colores con significado fijo, que no dependen del color del tema. Cada uno
/// tiene su versión para el tema claro y el oscuro, con contraste mínimo de
/// 4.5:1 (RNF-ACC-02), y acompaña siempre a un icono o texto (RNF-ACC-05).
enum StatusColor {
  neutral(
    lightBackground: Color(0xFFECEFF1),
    lightForeground: Color(0xFF37474F),
    darkBackground: Color(0xFF2B3338),
    darkForeground: Color(0xFFD5DEE3),
  ),
  success(
    lightBackground: Color(0xFFD7F0DC),
    lightForeground: Color(0xFF1E5631),
    darkBackground: Color(0xFF17402A),
    darkForeground: Color(0xFFBFEBCB),
  ),
  progress(
    lightBackground: Color(0xFFE3F0FB),
    lightForeground: Color(0xFF0B4F8A),
    darkBackground: Color(0xFF12364F),
    darkForeground: Color(0xFFBFE0FB),
  ),
  warning(
    lightBackground: Color(0xFFFFF4E5),
    lightForeground: Color(0xFF7A4100),
    darkBackground: Color(0xFF4A2E07),
    darkForeground: Color(0xFFFFDDB0),
  );

  const StatusColor({
    required this.lightBackground,
    required this.lightForeground,
    required this.darkBackground,
    required this.darkForeground,
  });

  final Color lightBackground;
  final Color lightForeground;
  final Color darkBackground;
  final Color darkForeground;

  Color background(Brightness brightness) =>
      brightness == Brightness.dark ? darkBackground : lightBackground;

  Color foreground(Brightness brightness) =>
      brightness == Brightness.dark ? darkForeground : lightForeground;
}
