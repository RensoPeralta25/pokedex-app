import '../../../../core/data/remote_failure.dart';
import '../../../../core/domain/pokemon_id.dart';
import '../../domain/pokemon_summary.dart';
import 'poke_api_graphql_client.dart';
import 'pokemon_catalog_dto.dart';

/// Página remota. El cursor sigue siendo un detalle de la capa data.
final class CatalogRemotePage {
  CatalogRemotePage({
    required List<PokemonSummary> items,
    required this.nextOffset,
  }) : items = List.unmodifiable(items);

  final List<PokemonSummary> items;
  final int? nextOffset;

  bool get hasMore => nextOffset != null;
}

/// Descarga páginas sin modificar el almacenamiento ni el estado de pantalla.
final class PokeApiCatalogSource {
  PokeApiCatalogSource({CatalogGraphqlRequest? request})
    : _request = request ?? PokeApiGraphqlClient().query;

  final CatalogGraphqlRequest _request;

  /// Solo lo que se guarda. `sprites` es un JSON de ~25 KB por Pokémon; con
  /// `path` PokéAPI devuelve únicamente las dos direcciones que se usan.
  static const _fields = r'''
    id
    name
    nationalNumber: pokemon_species_id
    species: pokemonspecy { generation_id }
    stats: pokemonstats { base_stat }
    types: pokemontypes(order_by: {slot: asc}) {
      type { name }
    }
    sprites: pokemonsprites(limit: 1, order_by: {id: asc}) {
      sprite: sprites(path: "front_default")
      artwork: sprites(path: "other[\"official-artwork\"].front_default")
    }
''';

  static const _pageQuery =
      r'''
query CatalogPage($limit: Int!, $offset: Int!) {
  pokemon(
    where: {is_default: {_eq: true}}
    order_by: [{pokemon_species_id: asc}, {id: asc}]
    limit: $limit
    offset: $offset
  ) {
'''
      '$_fields  }\n}';

  static const _pokemonQuery =
      r'''
query CatalogPokemon($id: Int!) {
  pokemon(where: {id: {_eq: $id}}) {
'''
      '$_fields  }\n}';

  Future<CatalogRemotePage> fetchPage({
    int offset = 0,
    int pageSize = 20,
  }) async {
    RangeError.checkNotNegative(offset, 'offset');
    RangeError.checkValueInInterval(pageSize, 1, 100, 'pageSize');

    // Un registro extra indica si existe otra página sin pedir un conteo.
    final rows = await _fetchRows(_pageQuery, {
      'limit': pageSize + 1,
      'offset': offset,
    });
    if (rows.length > pageSize + 1) {
      throw const FormatException('Página de Pokémon inválida');
    }
    final items = rows.take(pageSize).map(_parse).toList();

    return CatalogRemotePage(
      items: items,
      nextOffset: rows.length > pageSize ? offset + pageSize : null,
    );
  }

  /// Un solo Pokémon por ID; null si PokéAPI no lo tiene.
  Future<PokemonSummary?> fetchPokemon(PokemonId id) async {
    final rows = await _fetchRows(_pokemonQuery, {'id': id.value});
    return rows.isEmpty ? null : _parse(rows.first);
  }

  Future<List<Object?>> _fetchRows(
    String query,
    Map<String, Object> variables,
  ) async {
    final response = await _request(query, variables);
    final errors = response['errors'];
    if (errors != null && errors is! List) {
      throw const FormatException('Campo errors inválido en GraphQL');
    }
    final data = response['data'];
    if (errors is List && errors.isNotEmpty) {
      final first = errors.first;
      final message = first is Map ? first['message'] : null;
      // Con datos es una respuesta parcial: se descarta completa para no
      // guardar una página a medias.
      throw GraphqlResponseException(
        message is String ? 'PokéAPI: $message' : 'Error de GraphQL en PokéAPI',
        partial: data != null,
      );
    }

    final rows = data is Map<String, dynamic> ? data['pokemon'] : null;
    if (rows is! List) {
      throw const FormatException('Página de Pokémon inválida');
    }
    return rows;
  }

  static PokemonSummary _parse(Object? row) {
    if (row is! Map<String, dynamic>) {
      throw const FormatException('Registro de Pokémon inválido');
    }
    return PokemonCatalogDto.fromJson(row).toDomain();
  }
}
