import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/domain/connectivity_service.dart';
import '../core/domain/sync_activity_monitor.dart';
import '../features/catalog/domain/catalog_repository.dart';
import '../features/catalog/domain/catalog_snapshot.dart';

/// Barra global de estado (IND-01 a IND-07). Compone tres datos separados:
/// disponibilidad del servicio, actividad de sincronización y procedencia y
/// vigencia de lo que se ve.
class ConnectivityIndicator extends StatefulWidget {
  const ConnectivityIndicator({
    super.key,
    required this.connectivity,
    required this.syncActivity,
    required this.catalog,
    this.now,
  });

  /// Tiempo mínimo que «Sincronizando…» permanece visible: una descarga de
  /// milisegundos no produce un parpadeo (IND-06).
  static const minimumSyncDisplay = Duration(milliseconds: 800);

  final ConnectivityService connectivity;
  final SyncActivityMonitor syncActivity;
  final CatalogRepository catalog;
  final DateTime Function()? now;

  @override
  State<ConnectivityIndicator> createState() => _ConnectivityIndicatorState();
}

class _ConnectivityIndicatorState extends State<ConnectivityIndicator> {
  StreamSubscription<ConnectivityStatus>? _statusSubscription;
  StreamSubscription<SyncActivity>? _activitySubscription;
  StreamSubscription<CatalogSnapshot>? _catalogSubscription;
  ConnectivityStatus _status = ConnectivityStatus.unknown;
  SyncActivity _activity = SyncActivity.idle;
  DateTime? _lastUpdated;
  IndicatorState _shown = IndicatorState.checking;

  /// Activo mientras no se cumple el tiempo mínimo de «Sincronizando…».
  Timer? _syncHold;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(ConnectivityIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connectivity != widget.connectivity ||
        oldWidget.syncActivity != widget.syncActivity ||
        oldWidget.catalog != widget.catalog) {
      _cancel();
      _subscribe();
    }
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  void _subscribe() {
    _statusSubscription = widget.connectivity.watchStatus().listen((status) {
      _status = status;
      _update();
    });
    _activitySubscription = widget.syncActivity.watchActivity().listen((value) {
      _activity = value;
      _update();
    });
    _catalogSubscription = widget.catalog.watchCatalog().listen(
      (snapshot) {
        _lastUpdated = snapshot.lastUpdated;
        _update();
      },
      // La pantalla del catálogo ya informa los errores de lectura.
      onError: (Object _) {},
    );
  }

  void _cancel() {
    _statusSubscription?.cancel();
    _activitySubscription?.cancel();
    _catalogSubscription?.cancel();
    _syncHold?.cancel();
    _syncHold = null;
  }

  void _update() {
    if (!mounted) return;
    final next = IndicatorState.from(_status, _activity);
    if (next == IndicatorState.syncing && _shown != IndicatorState.syncing) {
      _syncHold = Timer(ConnectivityIndicator.minimumSyncDisplay, () {
        _syncHold = null;
        _update();
      });
    }
    setState(() {
      // Solo se retiene el paso a «En línea»: perder el servicio se muestra ya.
      if (_syncHold != null && next == IndicatorState.online) return;
      if (next != IndicatorState.syncing) {
        _syncHold?.cancel();
        _syncHold = null;
      }
      _shown = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.now ?? DateTime.now)();
    return _IndicatorBar(
      state: _shown,
      detail: dataOriginLabel(
        DataOrigin.from(_shown, _lastUpdated, now),
        _lastUpdated,
        now,
      ),
    );
  }
}

/// Procedencia de los datos visibles, distinta del estado de conexión: con red
/// recién recuperada los datos pueden seguir siendo los guardados (IND-04).
enum DataOrigin {
  none,
  local,
  remote;

  /// Hasta cuándo una descarga cuenta como dato actual de PokéAPI. Coincide
  /// con la vigencia del catálogo (PS-03).
  static const freshness = Duration(minutes: 15);

  static DataOrigin from(
    IndicatorState state,
    DateTime? lastUpdated,
    DateTime now,
  ) {
    if (lastUpdated == null) return none;
    final online =
        state == IndicatorState.online || state == IndicatorState.syncing;
    return online && now.difference(lastUpdated) < freshness ? remote : local;
  }
}

enum IndicatorState {
  checking('Verificando conexión…', Icons.wifi_find, _grey),
  online('En línea', Icons.cloud_done_outlined, _green),
  syncing('Sincronizando…', Icons.sync, _blue),
  offline('Sin conexión', Icons.cloud_off_outlined, _grey),
  serviceUnavailable('Servicio no disponible', Icons.warning_amber, _amber);

  const IndicatorState(this.label, this.icon, this.colors);

  final String label;
  final IconData icon;
  final ({Color background, Color foreground}) colors;

  static IndicatorState from(
    ConnectivityStatus status,
    SyncActivity activity,
  ) => switch (status) {
    ConnectivityStatus.unknown => checking,
    ConnectivityStatus.offline => offline,
    ConnectivityStatus.serviceUnavailable => serviceUnavailable,
    ConnectivityStatus.online =>
      activity == SyncActivity.syncing ? syncing : online,
  };
}

const _grey = (background: Color(0xFFECEFF1), foreground: Color(0xFF37474F));
const _green = (background: Color(0xFFE6F4EA), foreground: Color(0xFF1E5631));
const _blue = (background: Color(0xFFE3F0FB), foreground: Color(0xFF0B4F8A));
const _amber = (background: Color(0xFFFFF4E5), foreground: Color(0xFF7A4100));

String dataOriginLabel(DataOrigin origin, DateTime? lastUpdated, DateTime now) {
  if (origin == DataOrigin.none || lastUpdated == null) {
    return 'Sin datos guardados';
  }
  final local = lastUpdated.toLocal();
  final today = now.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  final time = '${two(local.hour)}:${two(local.minute)}';
  final sameDay =
      local.year == today.year &&
      local.month == today.month &&
      local.day == today.day;
  final when = sameDay ? time : '${two(local.day)}/${two(local.month)} $time';
  return origin == DataOrigin.remote
      ? 'Datos de PokéAPI · actualizados: $when'
      : 'Datos guardados · última actualización: $when';
}

class _IndicatorBar extends StatelessWidget {
  const _IndicatorBar({required this.state, required this.detail});

  final IndicatorState state;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colors = state.colors;
    final textTheme = Theme.of(context).textTheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Semantics(
        container: true,
        liveRegion: true,
        label: 'Estado de conexión: ${state.label}. $detail',
        child: ExcludeSemantics(
          child: Material(
            color: colors.background,
            child: SafeArea(
              bottom: false,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Padding(
                  key: ValueKey(state),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      SizedBox.square(
                        dimension: 20,
                        child: state == IndicatorState.syncing
                            ? Padding(
                                padding: const EdgeInsets.all(2),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colors.foreground,
                                ),
                              )
                            : Icon(
                                state.icon,
                                size: 20,
                                color: colors.foreground,
                              ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              state.label,
                              style: textTheme.labelLarge?.copyWith(
                                color: colors.foreground,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              detail,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.foreground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
