# KAN-38 / PKD-32 — Calidad y defensa (parcial)

La parte de código está lista. Faltan las mediciones y los ensayos, que necesitan el teléfono y a los dos integrantes.

## Qué se hizo

- Una prueba falla si un archivo importa una capa que no le corresponde.
- Guía de defensa con preguntas probables, dónde cambiar cada cosa y cómo ejecutar los escenarios.
- Análisis sin avisos y 159 pruebas en verde el 22/12/2026.

## Dónde mirar

| Archivo | Qué hace |
|---|---|
| `test/architecture_test.dart` | Vigila las capas |
| `docs/defensa.md` | Guía para los dos |

## Cómo probarlo

- `flutter analyze` y `flutter test`

## Para Javier

- **Lee `docs/defensa.md`:** los primeros 5 minutos son eliminatorios y pueden preguntarte por cualquier módulo.
- Falta medir rendimiento y memoria con `flutter run --profile`, y ensayar juntos dos veces.

*Se integra después de KAN-34.*
