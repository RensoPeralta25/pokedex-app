import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../data/pokedex_image_cache.dart';

/// Imagen de un Pokémon desde la caché en disco, con respaldo si falta (OF-08).
///
/// Es decorativa para los lectores de pantalla: quien la usa pone la etiqueta.
class PokemonImage extends StatelessWidget {
  const PokemonImage({
    super.key,
    this.artworkUrl,
    this.spriteUrl,
    this.cacheManager,
  });

  /// Null usa la caché de la aplicación.
  final BaseCacheManager? cacheManager;
  final Uri? artworkUrl;
  final Uri? spriteUrl;

  static const _placeholder = Icon(Icons.catching_pokemon, size: 32);

  @override
  Widget build(BuildContext context) {
    final artwork = artworkUrl;
    final sprite = spriteUrl;
    if (artwork == null && sprite == null) return _placeholder;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Se decodifica al tamaño del hueco, no al original (RNF-REN-04).
        final width = constraints.maxWidth.isFinite
            ? (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context))
                  .round()
            : null;

        Widget load(Uri url, {required Widget fallback}) => CachedNetworkImage(
          imageUrl: url.toString(),
          cacheManager: cacheManager ?? PokedexImageCache.instance,
          memCacheWidth: width,
          fit: BoxFit.contain,
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (context, url) => _placeholder,
          errorWidget: (context, url, error) => fallback,
        );

        final image = artwork != null && sprite != null && artwork != sprite
            ? load(artwork, fallback: load(sprite, fallback: _placeholder))
            : load(artwork ?? sprite!, fallback: _placeholder);
        return ExcludeSemantics(child: image);
      },
    );
  }
}
