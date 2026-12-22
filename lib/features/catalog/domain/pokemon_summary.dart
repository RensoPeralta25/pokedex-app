import '../../../core/domain/pokemon_id.dart';

/// Datos básicos del Pokémon para catálogo, detalle y favoritos.
final class PokemonSummary {
  PokemonSummary({
    required this.id,
    required this.name,
    this.nationalNumber,
    List<String> types = const [],
    this.artworkUrl,
    this.spriteUrl,
    this.generation,
    this.baseStatTotal,
  }) : types = List.unmodifiable(types);

  final PokemonId id;
  final String name;
  final int? nationalNumber;
  final List<String> types;
  final Uri? artworkUrl;
  final Uri? spriteUrl;

  /// Generación de la especie (1 a 9); null si aún no se descargó.
  final int? generation;

  /// Suma de las seis estadísticas base; null si aún no se descargó.
  final int? baseStatTotal;
}
