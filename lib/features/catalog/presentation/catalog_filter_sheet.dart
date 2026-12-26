import 'package:flutter/material.dart';

import '../domain/catalog_query.dart';
import 'pokemon_labels.dart';

/// Hoja de filtros y orden. Cada cambio se aplica al instante sobre los datos
/// locales, así el resultado se ve detrás de la hoja.
Future<void> showCatalogFilters(
  BuildContext context, {
  required CatalogQuery query,
  required ValueChanged<CatalogQuery> onChanged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _CatalogFilterSheet(initial: query, onChanged: onChanged),
);

class _CatalogFilterSheet extends StatefulWidget {
  const _CatalogFilterSheet({required this.initial, required this.onChanged});

  final CatalogQuery initial;
  final ValueChanged<CatalogQuery> onChanged;

  @override
  State<_CatalogFilterSheet> createState() => _CatalogFilterSheetState();
}

class _CatalogFilterSheetState extends State<_CatalogFilterSheet> {
  late CatalogQuery _query = widget.initial;

  void _change(CatalogQuery query) {
    setState(() => _query = query);
    widget.onChanged(query);
  }

  void _toggleType(String type) {
    final types = {..._query.types};
    if (!types.remove(type)) types.add(type);
    _change(_query.copyWith(types: types));
  }

  @override
  Widget build(BuildContext context) {
    final full = _query.types.length >= CatalogQuery.maxTypes;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _title(context, 'Ordenar por'),
            _chips([
              for (final (sort, label) in const [
                (CatalogSort.number, 'Número'),
                (CatalogSort.name, 'Nombre'),
                (CatalogSort.statTotal, 'Total de estadísticas'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _query.sort == sort,
                  // Por estadísticas interesa primero el más fuerte.
                  onSelected: (_) => _change(
                    _query.copyWith(
                      sort: sort,
                      descending: sort == CatalogSort.statTotal,
                    ),
                  ),
                ),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Orden inverso'),
              subtitle: Text(switch (_query.sort) {
                CatalogSort.name => 'De la Z a la A',
                _ => 'De mayor a menor',
              }),
              value: _query.descending,
              onChanged: (value) => _change(_query.copyWith(descending: value)),
            ),
            _title(context, 'Tipo'),
            const Text('Elige hasta dos; se muestran los que tienen ambos.'),
            const SizedBox(height: 8),
            _chips([
              for (final MapEntry(key: type, value: name)
                  in pokemonTypeNames.entries)
                FilterChip(
                  label: Text(name),
                  selected: _query.types.contains(type),
                  onSelected: full && !_query.types.contains(type)
                      ? null
                      : (_) => _toggleType(type),
                ),
            ]),
            _title(context, 'Generación'),
            _chips([
              for (final MapEntry(key: generation, value: region)
                  in pokemonRegions.entries)
                ChoiceChip(
                  label: Text('$generation · $region'),
                  selected: _query.generation == generation,
                  onSelected: (selected) => _change(
                    _query.copyWith(
                      generation: () => selected ? generation : null,
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Ver resultados'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  static Widget _chips(List<Widget> children) =>
      Wrap(spacing: 8, runSpacing: 4, children: children);
}
