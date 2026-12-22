import '../../../../core/domain/pokemon_id.dart';
import '../../domain/pokemon_summary.dart';

/// Forma de los datos de PokéAPI. El dominio recibe [PokemonSummary].
final class PokemonCatalogDto {
  PokemonCatalogDto.fromJson(Map<String, dynamic> json)
    : id = _positiveInt(json['id'], 'id'),
      name = _nonEmptyString(json['name'], 'name'),
      nationalNumber = _positiveInt(json['nationalNumber'], 'nationalNumber'),
      types = _parseTypes(json['types']),
      generation = _parseGeneration(json['species']),
      baseStatTotal = _parseStatTotal(json['stats']),
      _sprites = _parseSprites(json['sprites']);

  final int id;
  final String name;
  final int nationalNumber;
  final List<String> types;
  final int? generation;
  final int? baseStatTotal;
  final Map<String, dynamic> _sprites;

  PokemonSummary toDomain() => PokemonSummary(
    id: PokemonId(id),
    name: name,
    nationalNumber: nationalNumber,
    types: types,
    generation: generation,
    baseStatTotal: baseStatTotal,
    artworkUrl: _imageUri(_sprites['artwork']),
    spriteUrl: _imageUri(_sprites['sprite']),
  );

  static int _positiveInt(Object? value, String field) {
    if (value is! int || value <= 0) {
      throw FormatException('Campo inválido en el catálogo: $field');
    }
    return value;
  }

  static String _nonEmptyString(Object? value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Campo inválido en el catálogo: $field');
    }
    return value;
  }

  static List<String> _parseTypes(Object? value) {
    if (value is! List || value.isEmpty) {
      throw const FormatException('El Pokémon debe tener al menos un tipo');
    }
    return [
      for (final entry in value)
        if (entry case {'type': {'name': final Object? name}})
          _nonEmptyString(name, 'type.name')
        else
          throw const FormatException('Tipo de Pokémon inválido'),
    ];
  }

  static int? _parseGeneration(Object? value) => switch (value) {
    null => null,
    {'generation_id': null} => null,
    {'generation_id': final Object id} => _positiveInt(id, 'generation_id'),
    _ => throw const FormatException('Especie de Pokémon inválida'),
  };

  static int? _parseStatTotal(Object? value) {
    if (value == null) return null;
    if (value is! List) {
      throw const FormatException('Las estadísticas deben ser una lista');
    }
    if (value.isEmpty) return null;
    var total = 0;
    for (final entry in value) {
      if (entry case {'base_stat': final int stat} when stat >= 0) {
        total += stat;
      } else {
        throw const FormatException('Estadística de Pokémon inválida');
      }
    }
    return total;
  }

  static Map<String, dynamic> _parseSprites(Object? value) {
    if (value is! List) {
      throw const FormatException('La relación de sprites debe ser una lista');
    }
    if (value.isEmpty) return const {};

    final row = value.first;
    if (row is! Map<String, dynamic>) {
      throw const FormatException('Registro de sprites inválido');
    }
    return row;
  }

  static Uri? _imageUri(Object? value) {
    if (value is! String) return null;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return uri;
  }
}
