import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Vigila la regla de dependencia (P-04, RNF-MAN-02): si un archivo importa una
/// capa que no le corresponde, esta prueba lo nombra.
void main() {
  final imports = <String, List<String>>{
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File &&
          file.path.endsWith('.dart') &&
          !file.path.endsWith('.g.dart'))
        file.path.replaceAll(r'\', '/'): [
          for (final match in RegExp(
            r'''^import ['"]([^'"]+)['"]''',
            multiLine: true,
          ).allMatches(file.readAsStringSync()))
            match[1]!,
        ],
  };

  List<String> violations(
    String layer,
    bool Function(String import) forbidden, {
    Set<String> except = const {},
  }) => [
    for (final MapEntry(key: path, value: targets) in imports.entries)
      if (path.contains('/$layer/') && !except.contains(path))
        for (final target in targets)
          if (forbidden(target)) '$path → $target',
  ];

  bool infrastructure(String import) =>
      import.startsWith('package:drift') ||
      import.startsWith('package:connectivity_plus') ||
      import.startsWith('package:flutter_cache_manager') ||
      import.startsWith('package:cached_network_image') ||
      import == 'dart:io' ||
      import.contains('/database/');

  test('el dominio no depende de Flutter, infraestructura ni otras capas', () {
    expect(imports, isNotEmpty);
    expect(
      violations(
        'domain',
        (import) =>
            infrastructure(import) ||
            import.startsWith('package:flutter') ||
            import.contains('/data/') ||
            import.contains('/presentation/'),
      ),
      isEmpty,
    );
  });

  test('la presentación no conoce datos ni infraestructura', () {
    expect(
      violations(
        'presentation',
        (import) => infrastructure(import) || import.contains('/data/'),
        // Único punto que une los widgets con la caché de imágenes en disco.
        except: {'lib/core/presentation/pokemon_image.dart'},
      ),
      isEmpty,
    );
  });

  test('la capa de datos no conoce la presentación', () {
    expect(
      violations('data', (import) => import.contains('/presentation/')),
      isEmpty,
    );
  });
}
