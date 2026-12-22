import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/domain/pokemon_id.dart';
import '../domain/trivia_game.dart';
import '../domain/trivia_pokemon.dart';
import '../domain/trivia_result.dart';
import '../domain/trivia_rules.dart';

/// Estado explícito de la pantalla (OE-06).
enum TriviaPhase {
  /// La pestaña todavía no se ha abierto.
  idle,
  loading,
  loadFailed,
  insufficientData,
  ready,

  /// Pregunta abierta, con el tiempo corriendo.
  asking,

  /// Pregunta respondida: se muestra el Pokémon.
  revealed,
  finished,
}

/// Une las reglas con el reloj. No conoce widgets ni textos.
class TriviaController extends ChangeNotifier {
  TriviaController({
    required this.source,
    this.rules = const TriviaRules(),
    this.random,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const _tick = Duration(milliseconds: 200);

  final TriviaPokemonSource source;
  final TriviaRules rules;
  final Random? random;
  final DateTime Function() _now;

  TriviaPhase _phase = TriviaPhase.idle;
  List<TriviaPokemon> _pool = const [];
  TriviaGame? _game;
  TriviaResult? _result;

  Timer? _timer;
  DateTime? _runningSince;

  /// Tiempo de la pregunta acumulado antes de la última pausa.
  Duration _accumulated = Duration.zero;
  bool _paused = false;
  bool _disposed = false;

  TriviaPhase get phase => _phase;
  int get available => _pool.length;
  TriviaGame? get game => _game;
  TriviaResult? get result => _result;

  Duration get elapsed => switch (_runningSince) {
    null => _accumulated,
    final since => _accumulated + _now().difference(since),
  };

  Duration get remaining {
    final left = rules.timeLimit - elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  /// Busca Pokémon jugables. No interrumpe una partida ni un resultado.
  Future<void> load() async {
    if (_game != null) return;
    _setPhase(TriviaPhase.loading);
    try {
      _pool = await source.loadPlayable();
      if (_disposed || _game != null) return;
      _setPhase(
        rules.canPlay(_pool.length)
            ? TriviaPhase.ready
            : TriviaPhase.insufficientData,
      );
    } on Object {
      if (!_disposed) _setPhase(TriviaPhase.loadFailed);
    }
  }

  void start() {
    _result = null;
    _game = TriviaGame(pool: _pool, rules: rules, random: random);
    _ask();
  }

  void answer(PokemonId selected) {
    if (_phase != TriviaPhase.asking) return;
    // El tiempo se lee antes de detener el reloj.
    if (_game!.answer(selected, elapsed: elapsed)) _reveal();
  }

  /// Siguiente pregunta, o el resultado si era la última.
  void next() {
    final game = _game;
    if (game == null || _phase != TriviaPhase.revealed) return;
    if (game.next()) {
      _ask();
      return;
    }
    _result = game.result(playedAt: _now());
    _setPhase(TriviaPhase.finished);
  }

  /// Abandona la partida o cierra el resultado, sin guardar nada.
  Future<void> close() {
    _stopClock();
    _game = null;
    _result = null;
    return load();
  }

  /// Detiene el tiempo cuando la pantalla deja de verse.
  void pause() {
    if (_paused) return;
    _paused = true;
    if (_phase == TriviaPhase.asking) _stopClock();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    if (_phase == TriviaPhase.asking) _startClock();
  }

  void _ask() {
    _accumulated = Duration.zero;
    if (!_paused) _startClock();
    _setPhase(TriviaPhase.asking);
  }

  void _reveal() {
    _stopClock();
    _setPhase(TriviaPhase.revealed);
  }

  void _startClock() {
    _runningSince = _now();
    _timer?.cancel();
    _timer = Timer.periodic(_tick, (_) {
      if (remaining == Duration.zero && _game!.expire()) {
        _reveal();
      } else {
        notifyListeners();
      }
    });
  }

  void _stopClock() {
    _accumulated = elapsed;
    _runningSince = null;
    _timer?.cancel();
    _timer = null;
  }

  void _setPhase(TriviaPhase phase) {
    _phase = phase;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
