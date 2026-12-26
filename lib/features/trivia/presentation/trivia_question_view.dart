import 'package:flutter/material.dart';

import '../../../core/presentation/pokemon_image.dart';
import '../../../core/presentation/status_colors.dart';
import '../domain/trivia_pokemon.dart';
import '../domain/trivia_result.dart';
import 'trivia_controller.dart';
import 'trivia_strings.dart';

/// Pregunta abierta o ya respondida.
class TriviaQuestionView extends StatelessWidget {
  const TriviaQuestionView({
    super.key,
    required this.controller,
    required this.strings,
  });

  final TriviaController controller;
  final TriviaStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final game = controller.game!;
    final question = game.question;
    final answer = game.currentAnswer;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            children: [
              Text(strings.progress(game.questionNumber, game.totalQuestions)),
              Text(strings.score(game.score)),
            ],
          ),
          const SizedBox(height: 8),
          _TimeBar(controller: controller, strings: strings),
          const SizedBox(height: 16),
          Text(
            strings.question,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          _Silhouette(
            pokemon: question.answer,
            revealed: answer != null,
            label: answer == null
                ? strings.silhouette
                : question.answer.displayName,
          ),
          const SizedBox(height: 16),
          for (final option in question.options)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _OptionButton(
                option: option,
                correct: option.id == question.answer.id,
                answer: answer,
                strings: strings,
                onPressed: () => controller.answer(option.id),
              ),
            ),
          if (answer != null) ...[
            const SizedBox(height: 8),
            _Feedback(
              answer: answer,
              name: question.answer.displayName,
              strings: strings,
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: controller.next,
              child: Text(game.isFinished ? strings.seeResult : strings.next),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimeBar extends StatelessWidget {
  const _TimeBar({required this.controller, required this.strings});

  final TriviaController controller;
  final TriviaStrings strings;

  @override
  Widget build(BuildContext context) {
    final limit = controller.rules.timeLimit;
    final remaining = controller.remaining;
    // Redondea hacia arriba: «0» solo aparece cuando de verdad se acabó.
    final seconds = (remaining.inMilliseconds / 1000).ceil();
    return Row(
      children: [
        const ExcludeSemantics(child: Icon(Icons.timer_outlined, size: 20)),
        const SizedBox(width: 8),
        Expanded(
          child: ExcludeSemantics(
            child: LinearProgressIndicator(
              value: remaining.inMilliseconds / limit.inMilliseconds,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text('$seconds s', semanticsLabel: strings.secondsLeft(seconds)),
      ],
    );
  }
}

class _Silhouette extends StatelessWidget {
  const _Silhouette({
    required this.pokemon,
    required this.revealed,
    required this.label,
  });

  final TriviaPokemon pokemon;
  final bool revealed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final image = PokemonImage(
      // Otra clave por pregunta: no se ve un instante la imagen anterior.
      key: ValueKey(pokemon.id),
      artworkUrl: pokemon.imageUrl,
    );
    return Semantics(
      image: true,
      label: label,
      child: Container(
        height: 200,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: revealed
            ? image
            : ColorFiltered(
                // Pinta de un solo color los píxeles visibles de la imagen.
                colorFilter: ColorFilter.mode(
                  colors.onSurface,
                  BlendMode.srcIn,
                ),
                child: image,
              ),
      ),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({
    required this.option,
    required this.correct,
    required this.answer,
    required this.strings,
    required this.onPressed,
  });

  final TriviaPokemon option;
  final bool correct;
  final TriviaAnswer? answer;
  final TriviaStrings strings;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final answered = answer != null;
    final chosen = answered && answer!.selectedId == option.id;
    // Icono además de color: no depende de distinguir verde y rojo.
    final icon = switch ((answered, correct, chosen)) {
      (true, true, _) => Icon(
        Icons.check_circle,
        semanticLabel: strings.correct,
      ),
      (true, false, true) => Icon(Icons.cancel, semanticLabel: strings.wrong),
      _ => null,
    };
    final colors = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final highlighted = answered && (correct || chosen);

    return OutlinedButton.icon(
      onPressed: answered ? null : onPressed,
      icon: icon,
      label: Text(option.displayName, textAlign: TextAlign.center),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        disabledForegroundColor: highlighted
            ? (correct
                  ? StatusColor.success.foreground(brightness)
                  : colors.onErrorContainer)
            : colors.onSurfaceVariant,
        disabledBackgroundColor: highlighted
            ? (correct
                  ? StatusColor.success.background(brightness)
                  : colors.errorContainer)
            : null,
      ),
    );
  }
}

class _Feedback extends StatelessWidget {
  const _Feedback({
    required this.answer,
    required this.name,
    required this.strings,
  });

  final TriviaAnswer answer;
  final String name;
  final TriviaStrings strings;

  @override
  Widget build(BuildContext context) {
    final verdict = answer.isCorrect
        ? '${strings.correct} ${strings.points(answer.points)}'
        : answer.timedOut
        ? strings.timeUp
        : strings.wrong;
    return Semantics(
      liveRegion: true,
      child: Column(
        children: [
          Text(
            verdict,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(strings.answerWas(name), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
