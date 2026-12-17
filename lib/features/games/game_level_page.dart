import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/decor.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';
import 'scramble_type_screen.dart';

/// One line describing what a difficulty means for [game].
String describeDifficulty(GameId game, Difficulty d) {
  String range(int Function(Difficulty, int) f, String unit) =>
      '${f(d, 1)} to ${f(d, levelsPerDifficulty)} $unit';
  final questions =
      '${GameGenerator.roundsFor(d, 1)} to ${GameGenerator.roundsFor(d, levelsPerDifficulty)} questions, '
      '${GameGenerator.choicesFor(d)} choices';
  final flavour = switch ((game, d)) {
    (GameId.quiz, Difficulty.easy) => 'Everyday questions',
    (GameId.quiz, Difficulty.medium) => 'General knowledge',
    (GameId.quiz, Difficulty.hard) => 'History, places and science',
    (GameId.quiz, Difficulty.expert) => 'Tricky facts from around the world',
    (GameId.math, Difficulty.easy) => 'Adding and taking away up to 15',
    (GameId.math, Difficulty.medium) => 'Up to 80, and times 2 to 5 and 10',
    (GameId.math, Difficulty.hard) =>
      'Up to 200, times tables, sharing and change',
    (GameId.math, Difficulty.expert) =>
      'Two steps at once, big tables and change from 500',
    (GameId.saying, Difficulty.easy) => 'Very famous sayings',
    (GameId.saying, Difficulty.medium) => 'Well-known sayings',
    (GameId.saying, Difficulty.hard) => 'Less common sayings',
    (GameId.saying, Difficulty.expert) => 'Old sayings, look-alike endings',
    (GameId.oddOneOut, Difficulty.easy) => '3 words, very different groups',
    (GameId.oddOneOut, Difficulty.medium) =>
      '4 words, sometimes from close groups',
    (GameId.oddOneOut, Difficulty.hard) =>
      '4 words from groups that are easy to mix up',
    (GameId.oddOneOut, Difficulty.expert) =>
      '5 words from groups that are easy to mix up',
    (GameId.opposites, Difficulty.easy) => 'Simple words',
    (GameId.opposites, Difficulty.medium) => 'Everyday words',
    (GameId.opposites, Difficulty.hard) => 'Harder words',
    (GameId.opposites, Difficulty.expert) => 'Long words',
    (GameId.sequence, Difficulty.easy) => 'Counting and days of the week',
    (GameId.sequence, Difficulty.medium) => 'Jumps, doubling and months',
    (GameId.sequence, Difficulty.hard) => 'Growing and mixed patterns',
    (GameId.sequence, Difficulty.expert) =>
      'Two-rule patterns, adding pairs, cubes',
    (GameId.scramble, Difficulty.easy) => '4 and 5-letter words',
    (GameId.scramble, Difficulty.medium) =>
      '6-letter words, look-alike choices',
    (GameId.scramble, Difficulty.hard) =>
      '7 and 8-letter words, look-alike choices',
    (GameId.scramble, Difficulty.expert) =>
      '9 letters or more, look-alike choices',
    (GameId.pairs, _) =>
      range(GameGenerator.pairsFor, 'pairs') +
          (d.isAdvanced ? ', look-alike cards in one colour' : ''),
    (GameId.memory, _) => range(
      GameGenerator.memoryWordsFor,
      'words to remember',
    ),
    (GameId.tapOrder, Difficulty.expert) =>
      'Number, letter… ${range(GameGenerator.tilesFor, 'tiles')}, tiles move half way',
    (GameId.tapOrder, Difficulty.hard) =>
      'Number, letter, number… ${range(GameGenerator.tilesFor, 'tiles')}',
    (GameId.tapOrder, _) =>
      'Numbers 1 to ${GameGenerator.tilesFor(d, 1)}, then up to ${GameGenerator.tilesFor(d, levelsPerDifficulty)}',
    (GameId.colours, _) =>
      '${range(GameGenerator.coloursFor, 'colours to copy')}, '
          '${GameGenerator.colourRounds} rounds${d == Difficulty.expert ? ', faster' : ''}',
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
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  // Room for two lines, even with large text.
                  mainAxisExtent:
                      30 + 50 * MediaQuery.textScalerOf(context).scale(1),
                ),
                children: [
                  for (final level in Difficulty.values)
                    _DifficultyButton(
                      key: ValueKey('difficulty-${level.name}'),
                      label: level.label,
                      stars: progress.totalStars(game, level),
                      selected: level == d,
                      locked: !progress.isDifficultyUnlocked(game, level),
                      color: c,
                      onTap: () {
                        if (progress.isDifficultyUnlocked(game, level)) {
                          ref
                              .read(gameProgressProvider.notifier)
                              .chooseDifficulty(game, level);
                        } else {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Pass Hard level $levelsPerDifficulty to open Expert.',
                                  style: TextStyle(fontSize: 18),
                                ),
                              ),
                            );
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                describeDifficulty(game, d),
                style: theme.textTheme.bodyLarge,
              ),
              if (game == GameId.scramble) ...[
                const SizedBox(height: 20),
                Text('How to answer?', style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  key: const Key('scramble-mode'),
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: c,
                    selectedForegroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(56),
                    textStyle: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.touch_app_rounded),
                      label: Text('Pick'),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.keyboard_rounded),
                      label: Text('Type'),
                    ),
                  ],
                  selected: {ref.watch(scrambleTypingProvider)},
                  onSelectionChanged: (v) =>
                      ref.read(scrambleTypingProvider.notifier).set(v.first),
                ),
                const SizedBox(height: 6),
                Text(
                  ref.watch(scrambleTypingProvider)
                      ? 'Type the word yourself. Hint shows the next letter (half a point).'
                      : 'Pick the word from the choices.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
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
    super.key,
    required this.label,
    required this.stars,
    required this.selected,
    required this.locked,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int stars;
  final bool selected;
  final bool locked;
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
      label: locked ? '$label, locked' : '$label, $stars stars',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: selected ? color : scheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: selected ? color : scheme.outlineVariant, width: 2),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (locked) ...[
                        Icon(
                          Icons.lock_rounded,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: selected ? Colors.white : scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    locked
                        ? 'Pass Hard first'
                        : '★ $stars / ${levelsPerDifficulty * 3}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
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
