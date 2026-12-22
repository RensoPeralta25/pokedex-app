import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/domain/preferences_store.dart';
import '../domain/trivia_pokemon.dart';
import '../domain/trivia_progress.dart';
import 'trivia_controller.dart';
import 'trivia_progress_page.dart';
import 'trivia_question_view.dart';
import 'trivia_strings.dart';

class TriviaPage extends StatefulWidget {
  const TriviaPage({
    super.key,
    required this.source,
    required this.progress,
    required this.preferences,
    this.active = true,
    this.onOpenCatalog,
    this.random,
    this.now,
  });

  final TriviaPokemonSource source;
  final TriviaProgressRepository progress;
  final PreferencesStore preferences;

  /// Falso cuando otra pestaña está a la vista: la partida queda en pausa.
  final bool active;

  /// Acción sugerida cuando faltan datos para jugar.
  final VoidCallback? onOpenCatalog;

  /// Solo para pruebas: orden y reloj previsibles.
  final Random? random;
  final DateTime Function()? now;

  @override
  State<TriviaPage> createState() => _TriviaPageState();
}

class _TriviaPageState extends State<TriviaPage> {
  late final TriviaController _controller;
  late final AppLifecycleListener _lifecycle;
  TriviaLanguage _language = TriviaLanguage.es;
  bool _inForeground = true;

  @override
  void initState() {
    super.initState();
    _controller = TriviaController(
      source: widget.source,
      progress: widget.progress,
      random: widget.random,
      now: widget.now,
    );
    _lifecycle = AppLifecycleListener(
      onHide: () => _setForeground(false),
      onShow: () => _setForeground(true),
    );
    _restoreLanguage();
    _updateActivity();
  }

  @override
  void didUpdateWidget(TriviaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      // Avisar a los observadores durante la construcción no está permitido.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateActivity();
      });
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _setForeground(bool value) {
    _inForeground = value;
    _updateActivity();
  }

  /// Al volver a la pestaña se buscan de nuevo los Pokémon jugables: puede que
  /// el catálogo se haya descargado mientras tanto.
  void _updateActivity() {
    if (widget.active && _inForeground) {
      _controller.resume();
      unawaited(_controller.load());
    } else {
      _controller.pause();
    }
  }

  Future<void> _restoreLanguage() async {
    try {
      final saved = await widget.preferences.read(TriviaLanguage.preferenceKey);
      final language = TriviaLanguage.values.asNameMap()[saved];
      if (mounted && language != null) setState(() => _language = language);
    } on Object {
      // Sin preferencia legible se queda en español.
    }
  }

  void _selectLanguage(TriviaLanguage language) {
    setState(() => _language = language);
    unawaited(
      widget.preferences
          .write(TriviaLanguage.preferenceKey, language.name)
          .catchError((Object _) {}),
    );
  }

  void _openProgress(TriviaStrings strings) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          TriviaProgressPage(repository: widget.progress, strings: strings),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final strings = TriviaStrings.of(_language);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(strings.title),
          actions: [
            if (_controller.phase
                case TriviaPhase.asking || TriviaPhase.revealed)
              IconButton(
                tooltip: strings.quit,
                icon: const Icon(Icons.close),
                onPressed: _controller.close,
              )
            else
              IconButton(
                tooltip: strings.progressTitle,
                icon: const Icon(Icons.leaderboard_outlined),
                onPressed: () => _openProgress(strings),
              ),
            PopupMenuButton<TriviaLanguage>(
              tooltip: strings.language,
              icon: const Icon(Icons.translate),
              initialValue: _language,
              onSelected: _selectLanguage,
              itemBuilder: (_) => [
                for (final language in TriviaLanguage.values)
                  PopupMenuItem(value: language, child: Text(language.label)),
              ],
            ),
          ],
        ),
        body: SafeArea(child: _buildPhase(context, strings)),
      ),
    );
  }

  Widget _buildPhase(BuildContext context, TriviaStrings strings) =>
      switch (_controller.phase) {
        // Nada que animar mientras otra pestaña está a la vista.
        TriviaPhase.idle => const SizedBox.shrink(),
        TriviaPhase.loading => Center(
          child: CircularProgressIndicator(semanticsLabel: strings.loading),
        ),
        TriviaPhase.loadFailed => _TriviaMessage(
          icon: Icons.error_outline,
          title: strings.loadError,
          action: strings.retry,
          onAction: _controller.load,
        ),
        TriviaPhase.insufficientData => _TriviaMessage(
          icon: Icons.download_outlined,
          title: strings.question,
          detail: strings.notEnough(
            _controller.available,
            _controller.rules.minimumPokemon,
          ),
          action: strings.openCatalog,
          onAction: widget.onOpenCatalog,
        ),
        TriviaPhase.ready => _TriviaMessage(
          icon: Icons.quiz_outlined,
          title: strings.question,
          detail: '${strings.intro}\n\n${strings.rules(_controller.rules)}',
          action: strings.play,
          onAction: _controller.start,
        ),
        TriviaPhase.asking || TriviaPhase.revealed => TriviaQuestionView(
          controller: _controller,
          strings: strings,
        ),
        TriviaPhase.finished => _TriviaMessage(
          icon: Icons.emoji_events_outlined,
          title: strings.finalScore(_controller.result!.score),
          detail: strings.summary(
            _controller.result!.correctAnswers,
            _controller.result!.totalQuestions,
          ),
          action: strings.playAgain,
          onAction: _controller.start,
          extra: _ResultExtras(controller: _controller, strings: strings),
        ),
      };
}

class _TriviaMessage extends StatelessWidget {
  const _TriviaMessage({
    required this.icon,
    required this.title,
    required this.action,
    required this.onAction,
    this.detail,
    this.extra,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final String action;
  final VoidCallback? onAction;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            if (detail case final text?) ...[
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center),
            ],
            ?extra,
            const SizedBox(height: 24),
            FilledButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      ),
    );
  }
}

/// Récord y logros de la partida que acaba de terminar.
class _ResultExtras extends StatelessWidget {
  const _ResultExtras({required this.controller, required this.strings});

  final TriviaController controller;
  final TriviaStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final achievements = controller.newAchievements;
    return Column(
      children: [
        if (controller.isRecord)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(strings.newRecord, style: theme.textTheme.titleMedium),
          ),
        if (controller.saveFailed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              strings.saveFailed,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (achievements.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(strings.newAchievements, style: theme.textTheme.titleMedium),
          for (final achievement in achievements)
            AchievementTile(
              achievement: achievement,
              progress: achievement.target,
              unlockedAt: controller.result!.playedAt,
              strings: strings,
            ),
        ],
      ],
    );
  }
}
