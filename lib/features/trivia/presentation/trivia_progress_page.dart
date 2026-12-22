import 'package:flutter/material.dart';

import '../domain/trivia_progress.dart';
import 'trivia_strings.dart';

/// Ranking local y logros. Lee solo la base, así que funciona sin conexión.
class TriviaProgressPage extends StatefulWidget {
  const TriviaProgressPage({
    super.key,
    required this.repository,
    required this.strings,
  });

  final TriviaProgressRepository repository;
  final TriviaStrings strings;

  @override
  State<TriviaProgressPage> createState() => _TriviaProgressPageState();
}

class _TriviaProgressPageState extends State<TriviaProgressPage> {
  late final Stream<TriviaProgress> _progress = widget.repository
      .watchProgress();

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return Scaffold(
      appBar: AppBar(title: Text(strings.progressTitle)),
      body: StreamBuilder<TriviaProgress>(
        stream: _progress,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(strings.progressError));
          }
          final progress = snapshot.data;
          if (progress == null) {
            return Center(
              child: CircularProgressIndicator(semanticsLabel: strings.loading),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _title(context, strings.ranking),
              if (progress.ranking.isEmpty)
                Text(strings.emptyRanking)
              else
                for (final (index, entry) in progress.ranking.indexed)
                  _RankingTile(
                    position: index + 1,
                    entry: entry,
                    strings: strings,
                  ),
              _title(context, strings.achievements),
              for (final achievement in TriviaAchievement.values)
                AchievementTile(
                  achievement: achievement,
                  progress: achievement.progress(progress.stats),
                  unlockedAt: progress.unlocked[achievement],
                  strings: strings,
                ),
            ],
          );
        },
      ),
    );
  }

  static Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
}

class _RankingTile extends StatelessWidget {
  const _RankingTile({
    required this.position,
    required this.entry,
    required this.strings,
  });

  final int position;
  final RankingEntry entry;
  final TriviaStrings strings;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Text(
        '$position.',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      title: Text(strings.finalScore(entry.score)),
      subtitle: Text(
        '${strings.hits(entry.correctAnswers, entry.totalQuestions)} · '
        '${_date(entry.playedAt)}',
      ),
    ),
  );
}

/// Logro con su icono, umbral y avance. También se usa al terminar la partida.
class AchievementTile extends StatelessWidget {
  const AchievementTile({
    super.key,
    required this.achievement,
    required this.progress,
    required this.unlockedAt,
    required this.strings,
  });

  final TriviaAchievement achievement;
  final int progress;
  final DateTime? unlockedAt;
  final TriviaStrings strings;

  static const _icons = {
    TriviaAchievement.firstGame: Icons.flag,
    TriviaAchievement.streak: Icons.local_fire_department,
    TriviaAchievement.highScore: Icons.star,
    TriviaAchievement.perfectGame: Icons.workspace_premium,
    TriviaAchievement.veteran: Icons.military_tech,
    TriviaAchievement.expert: Icons.school,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final unlocked = unlockedAt;
    final target = achievement.target;
    final (name, goal) = strings.achievement(achievement);
    return MergeSemantics(
      child: Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: unlocked == null
                ? colors.surfaceContainerHighest
                : colors.primary,
            foregroundColor: unlocked == null
                ? colors.onSurfaceVariant
                : colors.onPrimary,
            // El candado distingue los pendientes sin depender del color.
            child: Icon(unlocked == null ? Icons.lock : _icons[achievement]),
          ),
          title: Text(name),
          subtitle: Text(
            unlocked == null
                ? '$goal\n${strings.pending(progress.clamp(0, target), target)}'
                : '$goal\n${strings.unlockedOn(_date(unlocked))}',
          ),
          isThreeLine: true,
        ),
      ),
    );
  }
}

String _date(DateTime date) {
  final local = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year}';
}
