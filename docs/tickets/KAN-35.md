# KAN-35 / PKD-29 — Temas claro y oscuro

La app sigue el tema del sistema o el que elija el usuario.

## Qué se hizo

- Botón en la barra del catálogo: sistema, claro u oscuro.
- La elección se conserva entre sesiones.
- El indicador y la trivia tienen colores propios para cada tema.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `lib/app/app_theme.dart` | Los dos temas |
| `lib/features/settings/` | Preferencia, controlador y botón |
| `lib/core/presentation/status_colors.dart` | Colores de estado con contraste comprobado |

## Cómo probarlo

- `flutter test test/settings`
- Cambiar el tema, cerrar la app y volver a abrirla.

## Para Javier

- No uses colores fijos: `Theme.of(context).colorScheme` o `StatusColor`. Si no, el detalle y los favoritos se verán mal en oscuro.

*Se integra después de KAN-32.*
