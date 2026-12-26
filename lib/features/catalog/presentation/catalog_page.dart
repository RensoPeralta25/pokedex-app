import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/domain/connectivity_service.dart';
import '../../../core/domain/sync_failure.dart';
import '../../pokemon_detail/presentation/pokemon_detail_page.dart';
import '../domain/catalog_query.dart';
import '../domain/catalog_repository.dart';
import '../domain/catalog_snapshot.dart';
import '../domain/catalog_sync.dart';
import '../domain/catalog_sync_trigger.dart';
import '../domain/exploration_preferences.dart';
import '../domain/pokemon_summary.dart';
import 'catalog_filter_sheet.dart';
import 'catalog_search_header.dart';
import 'pokemon_catalog_card.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    required this.repository,
    this.connectivity,
    this.sync,
    this.preferences,
    this.actions = const [],
  });

  final CatalogRepository repository;

  final ConnectivityService? connectivity;

  /// Cuando se recibe, decide si cada solicitud procede y evita descargas
  /// duplicadas. Sin él la pantalla se actualiza por su cuenta.
  final CatalogSync? sync;

  /// Restaura la última búsqueda al abrir y guarda cada cambio.
  final ExplorationPreferences? preferences;

  /// Acciones de la aplicación para la barra superior, ajenas al catálogo.
  final List<Widget> actions;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  /// Espera tras la última tecla antes de consultar (RF-CAT-03).
  static const _searchDebounce = Duration(milliseconds: 400);

  final _searchController = TextEditingController();
  Timer? _searchTimer;
  CatalogQuery _query = const CatalogQuery();

  StreamSubscription<CatalogSnapshot>? _catalogSubscription;
  StreamSubscription<ConnectivityStatus>? _connectivitySubscription;

  /// Última vista local. Al cambiar la búsqueda se conserva hasta que llega la
  /// nueva, para no parpadear.
  CatalogSnapshot? _catalog;
  bool _readFailed = false;
  bool _refreshing = false;
  bool _loadingNextPage = false;
  bool _loadingRemaining = false;
  bool _nextPageFailed = false;
  bool _refreshFailed = false;

  /// Explicación del último fallo, según su tipo (RNF-RES-05).
  String? _refreshFailureDetail;
  String? _nextPageFailureDetail;
  int _repositoryVersion = 0;
  int _imageGeneration = 0;

  bool get _busy => _refreshing || _loadingNextPage || _loadingRemaining;

  @override
  void initState() {
    super.initState();
    _listenConnectivity();
    _start();
  }

  /// Lee la búsqueda guardada antes de consultar, para no mostrar un instante
  /// el catálogo sin filtrar.
  Future<void> _start() async {
    if (widget.preferences case final preferences?) {
      final saved = await preferences.load();
      if (!mounted) return;
      _query = saved;
      _searchController.text = saved.search;
    }
    _watchCatalog(refreshOnFirstRead: true);
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    _catalogSubscription?.cancel();
    _connectivitySubscription?.cancel();
    super.dispose();
  }

  void _listenConnectivity() {
    _connectivitySubscription?.cancel();
    ConnectivityStatus? previous;
    _connectivitySubscription = widget.connectivity?.watchStatus().listen((
      status,
    ) {
      final reconnected =
          status == ConnectivityStatus.online &&
          (previous == ConnectivityStatus.offline ||
              previous == ConnectivityStatus.serviceUnavailable);
      previous = status;
      if (reconnected && mounted) {
        setState(() => _imageGeneration++);
        _refresh(trigger: CatalogSyncTrigger.reconnect);
      }
    });
  }

  @override
  void didUpdateWidget(CatalogPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connectivity != widget.connectivity) _listenConnectivity();
    if (oldWidget.repository != widget.repository) {
      _repositoryVersion++;
      _catalog = null;
      _refreshing = false;
      _loadingNextPage = false;
      _loadingRemaining = false;
      _nextPageFailed = false;
      _refreshFailed = false;
      _watchCatalog(refreshOnFirstRead: true);
    }
  }

  void _watchCatalog({bool refreshOnFirstRead = false}) {
    final version = _repositoryVersion;
    var refreshPending = refreshOnFirstRead;
    _readFailed = false;
    _catalogSubscription?.cancel();
    _catalogSubscription = widget.repository
        .watchCatalog(_query)
        .listen(
          (snapshot) {
            if (!mounted) return;
            setState(() {
              _catalog = snapshot;
              _readFailed = false;
            });
            if (!refreshPending) return;
            refreshPending = false;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && version == _repositoryVersion) {
                _refresh(trigger: CatalogSyncTrigger.appStart);
              }
            });
          },
          onError: (Object _) {
            if (mounted) setState(() => _readFailed = true);
          },
        );
  }

  void _onSearchChanged(String text) {
    _searchTimer?.cancel();
    _searchTimer = Timer(
      _searchDebounce,
      () => _applyQuery(_query.copyWith(search: text)),
    );
  }

  void _applyQuery(CatalogQuery query) {
    if (!mounted || query == _query) return;
    setState(() => _query = query);
    _watchCatalog();
    // Si no se puede guardar, la búsqueda actual sigue funcionando.
    unawaited(widget.preferences?.save(query).catchError((Object _) {}));
  }

  void _resetQuery() {
    _searchTimer?.cancel();
    _searchController.clear();
    _applyQuery(const CatalogQuery());
  }

  Future<void> _openFilters() => showCatalogFilters(
    context,
    query: _query,
    // El texto pendiente del buscador no se pierde al cambiar un filtro.
    onChanged: (query) =>
        _applyQuery(query.copyWith(search: _searchController.text)),
  );

  Future<void> _refresh({
    bool resubscribe = false,
    CatalogSyncTrigger trigger = CatalogSyncTrigger.manual,
  }) async {
    if (_busy) return;
    final repository = widget.repository;
    final coordinator = widget.sync;
    final version = _repositoryVersion;
    setState(() {
      _refreshing = true;
      _refreshFailed = false;
      _refreshFailureDetail = null;
    });

    try {
      // Sin coordinador la pantalla pide la actualización directamente: así
      // sigue siendo utilizable de forma aislada.
      await (coordinator == null
          ? repository.refresh()
          : coordinator.request(trigger));
      if (!mounted || version != _repositoryVersion) return;
      setState(() {
        _refreshing = false;
        _nextPageFailed = false;
      });
      // Recover even if the stream that reported a read error has closed.
      if (resubscribe) _watchCatalog();
    } catch (error) {
      if (!mounted || version != _repositoryVersion) return;
      setState(() {
        _refreshFailed = true;
        _refreshFailureDetail = _describeFailure(error);
        _refreshing = false;
      });
    }
  }

  Future<void> _loadNextPage() => _load(
    widget.repository.loadNextPage,
    (loading) => _loadingNextPage = loading,
  );

  Future<void> _loadRemaining() => _load(
    widget.repository.loadRemaining,
    (loading) => _loadingRemaining = loading,
  );

  Future<void> _load(
    Future<void> Function() operation,
    void Function(bool loading) mark,
  ) async {
    if (_busy) return;
    final version = _repositoryVersion;
    setState(() {
      mark(true);
      _nextPageFailed = false;
      _nextPageFailureDetail = null;
    });

    try {
      await operation();
    } catch (error) {
      if (mounted && version == _repositoryVersion) {
        _nextPageFailed = true;
        _nextPageFailureDetail = _describeFailure(error);
      }
    } finally {
      if (mounted && version == _repositoryVersion) {
        setState(() => mark(false));
      }
    }
  }

  void _openDetail(PokemonSummary pokemon) {
    // Abrir el detalle compara ese Pokémon con PokéAPI sin bloquear la
    // navegación (OF-20). Si algo se restaura, llega por la base local.
    final coordinator = widget.sync;
    if (coordinator != null) unawaited(coordinator.verifyPokemon(pokemon.id));

    final saved = widget.repository.watchPokemon(pokemon.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StreamBuilder<PokemonSummary?>(
          stream: saved,
          builder: (_, snapshot) =>
              PokemonDetailPage(pokemon: snapshot.data ?? pokemon),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pokédex'), actions: widget.actions),
    body: SafeArea(top: false, bottom: false, child: _buildBody()),
  );

  Widget _buildBody() {
    final catalog = _catalog;
    if (catalog == null || catalog.localCount == 0) {
      if (_refreshing || (catalog == null && !_readFailed && !_refreshFailed)) {
        return const Center(
          child: CircularProgressIndicator(semanticsLabel: 'Cargando catálogo'),
        );
      }
      if (_refreshFailed || _readFailed) {
        return _CatalogMessage(
          icon: Icons.cloud_off_outlined,
          message: 'No se pudo cargar el catálogo.',
          detail: _refreshFailureDetail,
          action: FilledButton.icon(
            onPressed: () => _refresh(resubscribe: true),
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        );
      }
      return const _CatalogMessage(
        icon: Icons.catching_pokemon,
        message: 'No hay Pokémon disponibles.',
      );
    }

    return Column(
      children: [
        Expanded(
          // Actualización manual: arrastrar hacia abajo pide la
          // sincronización en cualquier momento.
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: LayoutBuilder(
              builder: (context, constraints) => CustomScrollView(
                // El gesto de arrastre debe existir aunque las tarjetas quepan
                // en pantalla.
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                // Avisos y botones se desplazan con la lista: fijos, con texto
                // al 200 % casi no dejarían ver las tarjetas (RNF-ACC-04).
                slivers: [
                  SliverToBoxAdapter(
                    child: CatalogSearchHeader(
                      controller: _searchController,
                      query: _query,
                      catalog: catalog,
                      downloading: _loadingRemaining,
                      onSearchChanged: _onSearchChanged,
                      onQueryChanged: _applyQuery,
                      onOpenFilters: _openFilters,
                      onReset: _resetQuery,
                      onDownloadAll: _busy ? null : _loadRemaining,
                    ),
                  ),
                  if (_refreshFailed)
                    SliverToBoxAdapter(
                      child: _CatalogFooter(
                        message: 'No se pudo actualizar el catálogo.',
                        detail: _refreshFailureDetail,
                        action: TextButton(
                          onPressed: _busy ? null : _refresh,
                          child: const Text('Reintentar actualización'),
                        ),
                      ),
                    ),
                  if (catalog.items.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _CatalogMessage(
                        icon: Icons.search_off,
                        message: 'Ningún Pokémon descargado coincide.',
                        detail: catalog.hasMore
                            ? 'El catálogo está incompleto: puede aparecer al '
                                  'descargarlo todo.'
                            : null,
                        action: FilledButton.tonal(
                          onPressed: _resetQuery,
                          child: const Text('Quitar búsqueda y filtros'),
                        ),
                      ),
                    )
                  else
                    _buildGrid(context, catalog.items, constraints.maxWidth),
                  if (_loadingNextPage || catalog.hasMore)
                    SliverToBoxAdapter(child: _buildNextPage()),
                ],
              ),
            ),
          ),
        ),
        if (_refreshing)
          const LinearProgressIndicator(
            semanticsLabel: 'Actualizando catálogo',
          ),
      ],
    );
  }

  Widget _buildNextPage() => _loadingNextPage
      ? const _CatalogFooter(
          action: CircularProgressIndicator(
            semanticsLabel: 'Cargando más Pokémon',
          ),
        )
      : _CatalogFooter(
          message: _nextPageFailed
              ? 'No se pudo cargar la siguiente página.'
              : null,
          detail: _nextPageFailed ? _nextPageFailureDetail : null,
          action: FilledButton.tonal(
            onPressed: _busy ? null : _loadNextPage,
            child: Text(_nextPageFailed ? 'Reintentar página' : 'Cargar más'),
          ),
        );

  Widget _buildGrid(
    BuildContext context,
    List<PokemonSummary> items,
    double width,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final minCardWidth = 152 * textScale.clamp(1.0, 2.0);
    final columns = ((width - 20) / (minCardWidth + 12)).floor().clamp(1, 4);

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      sliver: SliverGrid.builder(
        itemCount: items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: 128 + 112 * textScale,
        ),
        itemBuilder: (context, index) {
          final pokemon = items[index];
          return PokemonCatalogCard(
            key: ValueKey(pokemon.id),
            pokemon: pokemon,
            onTap: () => _openDetail(pokemon),
            imageGeneration: _imageGeneration,
          );
        },
      ),
    );
  }
}

class _CatalogMessage extends StatelessWidget {
  const _CatalogMessage({
    required this.icon,
    required this.message,
    this.detail,
    this.action,
  });

  final IconData icon;
  final String message;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          if (detail case final text?) ...[
            const SizedBox(height: 4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (action case final button?) ...[
            const SizedBox(height: 16),
            button,
          ],
        ],
      ),
    ),
  );
}

class _CatalogFooter extends StatelessWidget {
  const _CatalogFooter({required this.action, this.message, this.detail});

  final Widget action;
  final String? message;
  final String? detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        if (message case final text?) Text(text, textAlign: TextAlign.center),
        if (detail case final text?)
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        action,
      ],
    ),
  );
}

/// Texto para el usuario según el tipo de fallo. Null si no es un fallo de
/// sincronización conocido: basta con el mensaje general.
String? _describeFailure(Object error) => switch (error) {
  SyncFailure(kind: SyncFailureKind.noConnection) =>
    'No hay conexión a Internet.',
  SyncFailure(kind: SyncFailureKind.timeout) =>
    'PokéAPI tardó demasiado en responder.',
  SyncFailure(kind: SyncFailureKind.serviceUnavailable) =>
    'PokéAPI no está disponible en este momento.',
  SyncFailure(kind: SyncFailureKind.rateLimited) =>
    'Demasiadas solicitudes a PokéAPI; espera un momento.',
  SyncFailure(kind: SyncFailureKind.graphql) => 'PokéAPI rechazó la consulta.',
  SyncFailure(kind: SyncFailureKind.partialResponse) =>
    'PokéAPI devolvió datos incompletos; no se guardaron.',
  SyncFailure(kind: SyncFailureKind.invalidResponse) =>
    'La respuesta de PokéAPI no es válida.',
  _ => null,
};
