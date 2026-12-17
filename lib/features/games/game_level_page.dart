import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/decor.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';

/// One line describing what a difficulty means for [game].
String describeDifficulty(GameId game, Difficulty d) {
  String range(int Function(Difficulty, int) f, String unit) =>
      '${f(d, 1)} to ${f(d, levelsPerDifficulty)} $unit';
  final questions =
      '${GameGenerator.roundsFor(1)} to ${GameGenerator.roundsFor(levelsPerDifficulty)} questions, '
      '${GameGenerator.choicesFor(d)} choices';
  final flavour = switch ((game, d)) {
    (GameId.quiz, Difficulty.easy) => 'Everyday questions',
    (GameId.quiz, Difficulty.medium) => 'General knowledge',
    (GameId.quiz, Difficulty.hard) => 'History, places and science',
    (GameId.math, Difficulty.easy) => 'Adding and taking away up to 10',
    (GameId.math, Difficulty.medium) => 'Up to 50, and times 2, 5 and 10',
    (GameId.math, Difficulty.hard) => 'Up to 100, times tables and giving change',
    (GameId.saying, Difficulty.easy) => 'Very famous sayings',
    (GameId.saying, Difficulty.medium) => 'Well-known sayings',
    (GameId.saying, Difficulty.hard) => 'Less common sayings',
    (GameId.oddOneOut, Difficulty.easy) => '3 words, very different groups',
    (GameId.oddOneOut, Difficulty.medium) => '4 words',
    (GameId.oddOneOut, Difficulty.hard) => '4 words from groups that are easy to mix up',
    (GameId.opposites, Difficulty.easy) => 'Simple words',
    (GameId.opposites, Difficulty.medium) => 'Everyday words',
    (GameId.opposites, Difficulty.hard) => 'Harder words',
    (GameId.sequence, Difficulty.easy) => 'Counting and days of the week',
    (GameId.sequence, Difficulty.medium) => 'Jumps, doubling and months',
    (GameId.sequence, Difficulty.hard) => 'Growing and mixed patterns',
    (GameId.scramble, Difficulty.easy) => '4-letter words',
    (GameId.scramble, Difficulty.medium) => '5 and 6-letter words',
    (GameId.scramble, Difficulty.hard) => '7 and 8-letter words',
    (GameId.pairs, _) => range(GameGenerator.pairsFor, 'pairs') +
        (d == Difficulty.hard ? ', look-alike cards in one colour' : ''),
    (GameId.memory, _) => range(GameGenerator.memoryWordsFor, 'words to remember'),
    (GameId.tapOrder, Difficulty.hard) =>
      'Number, letter, number… ${range(GameGenerator.tilesFor, 'tiles')}',
    (GameId.tapOrder, _) =>
      'Numbers 1 to ${GameGenerator.tilesFor(d, 1)}, then up to ${GameGenerator.tilesFor(d, levelsPerDifficulty)}',
    (GameId.colours, _) => '${range(GameGenerator.coloursFor, 'colours to copy')}, '
        '${GameGenerator.colourRounds} rounds',
  };
  return switch (game) {
    GameId.pairs || GameId.memory || GameId.colours || GameId.tapOrder =>
      flavour,
    _ => '$flavour. $questions.',
  };
}

/// Pick a difficulty and a level for one game.
class GameLevelPage extends ConsumerWidget {
  const GameLevelPage({super.key, required this.game});
  final GameId game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = ref.watch(gameProgressProvider);
    final d = progress.difficultyFor(game);
    final current = progress.currentLevel(game, d);
    final c = game.color;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        leading: IconButton(
          iconSize: 32,
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(game.label),
      ),
      body: WarmBackground(
        accent: c,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
            children: [
              GradientHeader(
                title: game.label,
                subtitle: '${game.blurb} No timer.',
                accent: c,
                icon: game.icon,
              ),
              const SizedBox(height: 20),
              Text('How hard?', style: theme.textTheme.titleLarge),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final level in Difficulty.values) ...[
                    if (level != Difficulty.easy) const SizedBox(width: 10),
                    Expanded(
                      child: _DifficultyButton(
                        label: level.label,
                        stars: progress.totalStars(game, level),
                        selected: level == d,
                        color: c,
                        onTap: () =>
                            ref.read(gameProgressProvider.notifier).chooseDifficulty(game, level),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Text(describeDifficulty(game, d), style: theme.textTheme.bodyLarge),
              const SizedBox(height: 20),
              Text('Levels', style: theme.textTheme.titleLarge),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.05,
                children: [
                  for (var l = 1; l <= levelsPerDifficulty; l++)
                    _LevelTile(
                      level: l,
                      stars: progress.starsFor(game, d, l),
                      unlocked: progress.isUnlocked(game, d, l),
                      isCurrent: l == current,
                      color: c,
                      onTap: () => openGame(context, game, d, l),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              const SizedBox(height: 14),
              Text('Get 1 star to open the next level.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
            onPressed: () => openGame(context, game, d, current),
            icon: const Icon(Icons.play_arrow_rounded, size: 32),
            label: Text('Play level $current'),
          ),
        ),
      ),
    );
  }
}

class _DifficultyButton extends StatelessWidget {
  const _DifficultyButton({
    required this.label,
    required this.stars,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int stars;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      selected: selected,
      label: '$label, $stars stars',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: selected ? color : scheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: selected ? color : scheme.outlineVariant, width: 2),
            ),
            child: Column(
              children: [
                Text(label,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: selected ? Colors.white : scheme.onSurface,
                    )),
                Text('★ $stars / ${levelsPerDifficulty * 3}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : scheme.onSurfaceVariant,
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.level,
    required this.stars,
    required this.unlocked,
    required this.isCurrent,
    required this.color,
    required this.onTap,
  });

  final int level;
  final int stars;
  final bool unlocked;
  final bool isCurrent;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: unlocked,
      excludeSemantics: true,
      onTap: unlocked ? onTap : null,
      label: unlocked ? 'Level $level, $stars stars' : 'Level $level, locked',
      child: Opacity(
        opacity: unlocked ? 1 : 0.45,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: unlocked ? onTap : null,
            child: Ink(
              decoration: BoxDecoration(
                color: isCurrent ? color.withValues(alpha: 0.15) : scheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isCurrent ? color : scheme.outlineVariant,
                  width: isCurrent ? 3 : 1.5,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('$level',
                      style: TextStyle(
                          fontSize: 30, fontWeight: FontWeight.w900, color: scheme.onSurface)),
                  const SizedBox(height: 4),
                  if (unlocked)
                    StarRow(stars, size: 22)
                  else
                    Icon(Icons.lock_rounded, color: scheme.onSurfaceVariant, size: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
