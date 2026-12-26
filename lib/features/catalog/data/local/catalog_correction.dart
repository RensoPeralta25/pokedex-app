import '../../../../core/domain/pokemon_id.dart';

/// Registro local que no coincidía con PokéAPI y se restauró (OF-19).
final class CatalogCorrection {
  CatalogCorrection(this.id, List<String> fields)
    : fields = List.unmodifiable(fields);

  final PokemonId id;

  /// Campos distintos, con el valor local y el de PokéAPI, para el registro.
  final List<String> fields;

  @override
  String toString() => '#$id (${fields.join('; ')})';
}
