import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/widgets/decor.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';
import 'scramble_type_screen.dart';

/// One line describing what a difficulty means for [game].
String describeDifficulty(GameId game, Difficulty d) {
  Map<String, Object> range(int Function(Difficulty, int) f) =>
      {'min': f(d, 1), 'max': f(d, levelsPerDifficulty)};
  final q = {
    'min': GameGenerator.roundsFor(d, 1),
    'max': GameGenerator.roundsFor(d, levelsPerDifficulty),
    'choices': GameGenerator.choicesFor(d),
  };
  return switch ((game, d)) {
    (GameId.quiz, Difficulty.easy) =>
      tr('Everyday questions. {min} to {max} questions, {choices} choices.', q),
    (GameId.quiz, Difficulty.medium) =>
      tr('General knowledge. {min} to {max} questions, {choices} choices.', q),
    (GameId.quiz, Difficulty.hard) =>
      tr('History, places and science. {min} to {max} questions, {choices} choices.', q),
    (GameId.quiz, Difficulty.expert) =>
      tr('Tricky facts from around the world. {min} to {max} questions, {choices} choices.', q),
    (GameId.math, Difficulty.easy) =>
      tr('Adding and taking away up to 15. {min} to {max} questions, {choices} choices.', q),
    (GameId.math, Difficulty.medium) =>
      tr('Up to 80, and times 2 to 5 and 10. {min} to {max} questions, {choices} choices.', q),
    (GameId.math, Difficulty.hard) =>
      tr('Up to 200, times tables, sharing and change. {min} to {max} questions, {choices} choices.', q),
    (GameId.math, Difficulty.expert) =>
      tr('Two steps at once, big tables and change from 500. {min} to {max} questions, {choices} choices.', q),
    (GameId.saying, Difficulty.easy) =>
      tr('Very famous sayings. {min} to {max} questions, {choices} choices.', q),
    (GameId.saying, Difficulty.medium) =>
      tr('Well-known sayings. {min} to {max} questions, {choices} choices.', q),
    (GameId.saying, Difficulty.hard) =>
      tr('Less common sayings. {min} to {max} questions, {choices} choices.', q),
    (GameId.saying, Difficulty.expert) =>
      tr('Old sayings, look-alike endings. {min} to {max} questions, {choices} choices.', q),
    (GameId.oddOneOut, Difficulty.easy) =>
      tr('3 words, very different groups. {min} to {max} questions, {choices} choices.', q),
    (GameId.oddOneOut, Difficulty.medium) =>
      tr('4 words, sometimes from close groups. {min} to {max} questions, {choices} choices.', q),
    (GameId.oddOneOut, Difficulty.hard) =>
      tr('4 words from groups that are easy to mix up. {min} to {max} questions, {choices} choices.', q),
    (GameId.oddOneOut, Difficulty.expert) =>
      tr('5 words from groups that are easy to mix up. {min} to {max} questions, {choices} choices.', q),
    (GameId.opposites, Difficulty.easy) =>
      tr('Simple words. {min} to {max} questions, {choices} choices.', q),
    (GameId.opposites, Difficulty.medium) =>
      tr('Everyday words. {min} to {max} questions, {choices} choices.', q),
    (GameId.opposites, Difficulty.hard) =>
      tr('Harder words. {min} to {max} questions, {choices} choices.', q),
    (GameId.opposites, Difficulty.expert) =>
      tr('Long words. {min} to {max} questions, {choices} choices.', q),
    (GameId.sequence, Difficulty.easy) =>
      tr('Counting and days of the week. {min} to {max} questions, {choices} choices.', q),
    (GameId.sequence, Difficulty.medium) =>
      tr('Jumps, doubling and months. {min} to {max} questions, {choices} choices.', q),
    (GameId.sequence, Difficulty.hard) =>
      tr('Growing and mixed patterns. {min} to {max} questions, {choices} choices.', q),
    (GameId.sequence, Difficulty.expert) =>
      tr('Two-rule patterns, adding pairs, cubes. {min} to {max} questions, {choices} choices.', q),
    (GameId.scramble, Difficulty.easy) =>
      tr('4 and 5-letter words. {min} to {max} questions, {choices} choices.', q),
    (GameId.scramble, Difficulty.medium) =>
      tr('6-letter words, look-alike choices. {min} to {max} questions, {choices} choices.', q),
    (GameId.scramble, Difficulty.hard) =>
      tr('7 and 8-letter words, look-alike choices. {min} to {max} questions, {choices} choices.', q),
    (GameId.scramble, Difficulty.expert) =>
      tr('9 letters or more, look-alike choices. {min} to {max} questions, {choices} choices.', q),
    (GameId.pairs, _) => d.isAdvanced
        ? tr('{min} to {max} pairs, look-alike cards in one colour',
            range(GameGenerator.pairsFor))
        : tr('{min} to {max} pairs', range(GameGenerator.pairsFor)),
    (GameId.memory, _) =>
      tr('{min} to {max} words to remember', range(GameGenerator.memoryWordsFor)),
    (GameId.tapOrder, Difficulty.expert) => tr(
        'Number, letter… {min} to {max} tiles, tiles move half way',
        range(GameGenerator.tilesFor)),
    (GameId.tapOrder, Difficulty.hard) =>
      tr('Number, letter, number… {min} to {max} tiles', range(GameGenerator.tilesFor)),
    (GameId.tapOrder, _) =>
      tr('Numbers 1 to {min}, then up to {max}', range(GameGenerator.tilesFor)),
    (GameId.colours, Difficulty.expert) => tr(
        '{min} to {max} colours to copy, {rounds} rounds, faster',
        {...range(GameGenerator.coloursFor), 'rounds': GameGenerator.colourRounds}),
    (GameId.colours, _) => tr('{min} to {max} colours to copy, {rounds} rounds',
        {...range(GameGenerator.coloursFor), 'rounds': GameGenerator.colourRounds}),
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
          tooltip: tr('Back'),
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
                subtitle: tr('{blurb} No timer.', {'blurb': game.blurb}),
                accent: c,
                icon: game.icon,
              ),
              const SizedBox(height: 20),
              Text(tr('How hard?'), style: theme.textTheme.titleLarge),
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
                              SnackBar(
                                content: Text(
                                  tr('Pass Hard level {level} to open Expert.',
                                      {'level': levelsPerDifficulty}),
                                  style: const TextStyle(fontSize: 18),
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
                Text(tr('How to answer?'), style: theme.textTheme.titleLarge),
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
                  segments: [
                    ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.touch_app_rounded),
                      label: Text(tr('Pick')),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.keyboard_rounded),
                      label: Text(tr('Type')),
                    ),
                  ],
                  selected: {ref.watch(scrambleTypingProvider)},
                  onSelectionChanged: (v) =>
                      ref.read(scrambleTypingProvider.notifier).set(v.first),
                ),
                const SizedBox(height: 6),
                Text(
                  ref.watch(scrambleTypingProvider)
                      ? tr('Type the word yourself. Hint shows the next letter (half a point).')
                      : tr('Pick the word from the choices.'),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 20),
              Text(tr('Levels'), style: theme.textTheme.titleLarge),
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
              Text(tr('Get 1 star to open the next level.'),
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
            label: Text(tr('Play level {level}', {'level': current})),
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
      label: locked
          ? tr('{name}, locked', {'name': label})
          : stars == 1
          ? tr('{name}, 1 star', {'name': label})
          : tr('{name}, {n} stars', {'name': label, 'n': stars}),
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
                        ? tr('Pass Hard first')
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
      label: !unlocked
          ? tr('Level {level}, locked', {'level': level})
          : stars == 1
          ? tr('Level {level}, 1 star', {'level': level})
          : tr('Level {level}, {n} stars', {'level': level, 'n': stars}),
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
