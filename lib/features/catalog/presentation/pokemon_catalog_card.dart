import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../../core/presentation/pokemon_image.dart';
import '../domain/pokemon_summary.dart';
import 'pokemon_labels.dart';

class PokemonCatalogCard extends StatelessWidget {
  const PokemonCatalogCard({
    super.key,
    required this.pokemon,
    required this.onTap,
    this.imageGeneration = 0,
    this.imageCache,
  });

  final PokemonSummary pokemon;
  final VoidCallback onTap;

  /// Al cambiar, las imágenes que fallaron se vuelven a intentar.
  final int imageGeneration;

  /// Solo para pruebas; por defecto, la caché de la aplicación.
  final BaseCacheManager? imageCache;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = pokemon.nationalNumber;
    final types = pokemon.types
        .map((type) => pokemonTypeNames[type] ?? type)
        .join(' · ');

    // Un solo elemento para el lector de pantalla: «#001, Bulbasaur, Planta ·
    // Veneno, botón».
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 100,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: PokemonImage(
                          key: ValueKey(imageGeneration),
                          cacheManager: imageCache,
                          artworkUrl: pokemon.artworkUrl,
                          spriteUrl: pokemon.spriteUrl,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (number != null)
                    Text(
                      '#${number.toString().padLeft(3, '0')}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  Text(
                    pokemon.name,
                    style: theme.textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (types.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      types,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
