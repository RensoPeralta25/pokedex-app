/// Dirección única de PokéAPI: la usan la descarga y la comprobación de
/// disponibilidad, así el indicador describe el mismo servicio que se consulta.
///
/// Se puede cambiar al compilar para simular la API caída con red activa. Este
/// puerto local rechaza la conexión, igual que un servidor apagado:
/// `flutter run --dart-define=POKEAPI_ENDPOINT=http://127.0.0.1:9`
final Uri pokeApiEndpoint = Uri.parse(
  const String.fromEnvironment(
    'POKEAPI_ENDPOINT',
    defaultValue: 'https://graphql.pokeapi.co/v1beta2',
  ),
);
