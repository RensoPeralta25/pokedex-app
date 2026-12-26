import 'package:dart_final_project/core/domain/pokemon_id.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_query.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_repository.dart';
import 'package:dart_final_project/features/catalog/domain/catalog_snapshot.dart';
import 'package:dart_final_project/features/catalog/domain/pokemon_summary.dart';
import 'package:dart_final_project/features/trivia/data/local_trivia_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('solo usa Pokémon con una imagen guardada en el dispositivo', () async {
    final source = LocalTriviaSource(
      catalog: _Catalog(4),
      isCached: (url) async => const {
        'https://img.test/art/1.png',
        'https://img.test/sprite/1.png',
        'https://img.test/sprite/2.png',
      }.contains('$url'),
    );

    final playable = await source.loadPlayable();
    expect(
      {for (final p in playable) p.id.value: '${p.imageUrl}'},
      {1: 'https://img.test/art/1.png', 2: 'https://img.test/sprite/2.png'},
    );
  });

  test('deja de revisar imágenes cuando ya tiene suficientes', () async {
    var checks = 0;
    final source = LocalTriviaSource(
      catalog: _Catalog(1000),
      isCached: (_) async {
        checks++;
        return true;
      },
    );
    expect(await source.loadPlayable(), hasLength(60));
    expect(checks, 60);
  });

  test('sin catálogo local devuelve una lista vacía', () async {
    final source = LocalTriviaSource(
      catalog: _Catalog(0),
      isCached: (_) async => true,
    );
    expect(await source.loadPlayable(), isEmpty);
  });
}

final class _Catalog extends Fake implements CatalogRepository {
  _Catalog(this.count);

  final int count;

  @override
  Stream<CatalogSnapshot> watchCatalog([
    CatalogQuery query = const CatalogQuery(),
  ]) => Stream.value(
    CatalogSnapshot(
      items: [
        for (var id = 1; id <= count; id++)
          PokemonSummary(
            id: PokemonId(id),
            name: 'pokemon-$id',
            artworkUrl: Uri.parse('https://img.test/art/$id.png'),
            spriteUrl: Uri.parse('https://img.test/sprite/$id.png'),
          ),
      ],
      hasMore: false,
    ),
  );
}
