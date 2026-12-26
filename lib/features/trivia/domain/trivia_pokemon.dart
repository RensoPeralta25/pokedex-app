import '../../../core/domain/pokemon_id.dart';

/// Pokémon con el que se puede jugar: tiene nombre e imagen guardados.
final class TriviaPokemon {
  const TriviaPokemon({
    required this.id,
    required this.name,
    required this.imageUrl,
  });

  final PokemonId id;

  /// Nombre de PokéAPI, en minúsculas y con guiones.
  final String name;

  /// Dirección de una imagen que ya está en la caché del dispositivo.
  final Uri imageUrl;

  /// Nombre para mostrar: `mr-mime` → `Mr Mime`.
  String get displayName => [
    for (final word in name.split('-'))
      if (word.isNotEmpty) word[0].toUpperCase() + word.substring(1),
  ].join(' ');
}

/// De dónde salen los Pokémon de la trivia. Solo devuelve los que se pueden
/// mostrar sin Internet, para que la partida no dependa de la red.
abstract interface class TriviaPokemonSource {
  Future<List<TriviaPokemon>> loadPlayable();
}
