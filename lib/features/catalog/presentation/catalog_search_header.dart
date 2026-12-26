import 'package:flutter/material.dart';

import '../domain/catalog_query.dart';
import '../domain/catalog_snapshot.dart';
import 'pokemon_labels.dart';

/// Buscador, filtros activos y aviso de catálogo parcial (RF-FIL-05).
class CatalogSearchHeader extends StatelessWidget {
  const CatalogSearchHeader({
    super.key,
    required this.controller,
    required this.query,
    required this.catalog,
    required this.downloading,
    required this.onSearchChanged,
    required this.onQueryChanged,
    required this.onOpenFilters,
    required this.onReset,
    required this.onDownloadAll,
  });

  final TextEditingController controller;
  final CatalogQuery query;
  final CatalogSnapshot catalog;
  final bool downloading;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<CatalogQuery> onQueryChanged;
  final VoidCallback onOpenFilters;
  final VoidCallback onReset;

  /// Null mientras hay otra descarga en curso.
  final VoidCallback? onDownloadAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onSearchChanged,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                decoration: InputDecoration(
                  // Corta a propósito: con texto al 200 % debe leerse entera.
                  labelText: 'Buscar',
                  hintText: 'Nombre',
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                  suffixIcon: ValueListenableBuilder(
                    valueListenable: controller,
                    builder: (context, value, _) => value.text.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(
                            tooltip: 'Borrar búsqueda',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              controller.clear();
                              onQueryChanged(query.copyWith(search: ''));
                            },
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Filtrar y ordenar',
              icon: const Icon(Icons.tune),
              onPressed: onOpenFilters,
            ),
          ],
        ),
        if (!query.isDefault) ...[
          const SizedBox(height: 8),
          _ActiveFilters(
            query: query,
            onQueryChanged: onQueryChanged,
            onReset: onReset,
          ),
        ],
        if (query.isRestrictive)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Semantics(
              liveRegion: true,
              child: Text(
                '${catalog.items.length} de ${catalog.localCount} Pokémon '
                'descargados',
              ),
            ),
          ),
        if (catalog.hasMore)
          _PartialNotice(
            count: catalog.localCount,
            downloading: downloading,
            onDownloadAll: onDownloadAll,
          ),
      ],
    ),
  );
}

class _ActiveFilters extends StatelessWidget {
  const _ActiveFilters({
    required this.query,
    required this.onQueryChanged,
    required this.onReset,
  });

  final CatalogQuery query;
  final ValueChanged<CatalogQuery> onQueryChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final type in query.types)
        _chip(
          pokemonTypeNames[type] ?? type,
          () => onQueryChanged(
            query.copyWith(types: {...query.types}..remove(type)),
          ),
        ),
      if (query.generation case final generation?)
        _chip(
          'Gen. $generation',
          () => onQueryChanged(query.copyWith(generation: () => null)),
        ),
      if (query.sort != CatalogSort.number || query.descending)
        _chip(
          'Orden: ${catalogSortLabel(query.sort, descending: query.descending)}',
          () => onQueryChanged(
            query.copyWith(sort: CatalogSort.number, descending: false),
          ),
        ),
      TextButton(onPressed: onReset, child: const Text('Restablecer')),
    ],
  );

  static Widget _chip(String label, VoidCallback onDeleted) => InputChip(
    label: Text(label),
    onDeleted: onDeleted,
    deleteButtonTooltipMessage: 'Quitar $label',
  );
}

class _PartialNotice extends StatelessWidget {
  const _PartialNotice({
    required this.count,
    required this.downloading,
    required this.onDownloadAll,
  });

  final int count;
  final bool downloading;
  final VoidCallback? onDownloadAll;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    children: [
      Text(
        downloading
            ? 'Descargando catálogo… $count Pokémon'
            : 'Catálogo parcial: $count Pokémon descargados.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      if (!downloading)
        TextButton(
          onPressed: onDownloadAll,
          child: const Text('Descargar todo'),
        ),
    ],
  );
}

/// El sentido se describe con palabras: una flecha sola no dice qué va primero.
String catalogSortLabel(CatalogSort sort, {required bool descending}) =>
    switch ((sort, descending)) {
      (CatalogSort.number, false) => 'número, menor primero',
      (CatalogSort.number, true) => 'número, mayor primero',
      (CatalogSort.name, false) => 'nombre, A a Z',
      (CatalogSort.name, true) => 'nombre, Z a A',
      (CatalogSort.statTotal, false) => 'total base, menor primero',
      (CatalogSort.statTotal, true) => 'total base, mayor primero',
    };
