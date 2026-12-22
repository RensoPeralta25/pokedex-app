import 'dart:math';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../catalog/domain/catalog_repository.dart';
import '../../catalog/domain/pokemon_summary.dart';
import '../domain/trivia_pokemon.dart';

/// Elige Pokémon al azar entre los del catálogo local cuya imagen ya está en
/// disco. No descarga nada.
final class LocalTriviaSource implements TriviaPokemonSource {
  LocalTriviaSource({
    required this.catalog,
    required this.isCached,
    this.sampleSize = 60,
    Random? random,
  }) : _random = random ?? Random();

  factory LocalTriviaSource.forCache({
    required CatalogRepository catalog,
    required BaseCacheManager cache,
  }) => LocalTriviaSource(
    catalog: catalog,
    isCached: (url) async => await cache.getFileFromCache('$url') != null,
  );

  /// Comprobaciones de disco simultáneas.
  static const _batch = 20;

  final CatalogRepository catalog;
  final Future<bool> Function(Uri url) isCached;

  /// Con estos basta para una partida variada: no hace falta revisar las
  /// imágenes de todo el catálogo.
  final int sampleSize;
  final Random _random;

  @override
  Future<List<TriviaPokemon>> loadPlayable() async {
    final snapshot = await catalog.watchCatalog().first;
    final candidates = [...snapshot.items]..shuffle(_random);

    final playable = <TriviaPokemon>[];
    for (
      var start = 0;
      start < candidates.length && playable.length < sampleSize;
      start += _batch
    ) {
      final found = await Future.wait(
        candidates.skip(start).take(_batch).map(_toPlayable),
      );
      playable.addAll(found.nonNulls);
    }
    return playable;
  }

  /// Prefiere el arte oficial; el sprite sirve si es lo único guardado.
  Future<TriviaPokemon?> _toPlayable(PokemonSummary pokemon) async {
    for (final url in [pokemon.artworkUrl, pokemon.spriteUrl].nonNulls) {
      if (await isCached(url)) {
        return TriviaPokemon(id: pokemon.id, name: pokemon.name, imageUrl: url);
      }
    }
    return null;
  }
}
