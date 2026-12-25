# KAN-34 / PKD-28 — Accesibilidad

Una prueba recorre todas las pantallas actuales con los dos temas.

## Qué se hizo

- Comprueba contraste, objetivos de 48 dp y etiquetas.
- Repite el recorrido con texto al 200 % en una pantalla pequeña.
- Cada tarjeta se lee como un solo botón.
- «Cargar más» y los avisos se desplazan con la lista; fijos tapaban las tarjetas.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `test/accessibility/accessibility_test.dart` | Recorrido de pantallas |
| `lib/features/catalog/presentation/catalog_page.dart` | Avisos dentro de la lista |
| `lib/features/catalog/presentation/pokemon_catalog_card.dart` | Tarjeta como botón |

## Cómo probarlo

- `flutter test test/accessibility`
- Pendiente: comprobarlo con TalkBack en el teléfono.

## Para Javier

- Al terminar el detalle y los favoritos, agrégalos a `visitScreens` en esa prueba.

*Se integra después de KAN-35.*
