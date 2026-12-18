import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/speech.dart';
import '../../core/theme.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../data/event_logger.dart';
import '../../data/models/detection_event.dart';
import '../robot/ble_protocol.dart';
import '../robot/robot_controller.dart';
import 'choice_game_screen.dart';
import 'colours_game_screen.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'memory_game_screen.dart';
import 'pairs_game_screen.dart';
import 'scramble_type_screen.dart';
import 'tap_order_game_screen.dart';

const starColor = Color(0xFFFFB300);

extension GameStyle on GameId {
  Color get color => switch (this) {
        GameId.tapOrder => const Color(0xFF00838F),
        GameId.quiz => EggColors.lavender,
        GameId.pairs => EggColors.teal,
        GameId.oddOneOut => EggColors.rose,
        GameId.math => EggColors.sky,
        GameId.saying => EggColors.yolkDeep,
        GameId.memory => EggColors.coral,
        GameId.opposites => EggColors.leaf,
        GameId.sequence => const Color(0xFF3949AB),
        GameId.scramble => const Color(0xFF8D6E63),
        GameId.colours => const Color(0xFF5E35B1),
      };

  IconData get icon => switch (this) {
        GameId.tapOrder => Icons.format_list_numbered_rounded,
        GameId.quiz => Icons.quiz_rounded,
        GameId.pairs => Icons.grid_view_rounded,
        GameId.oddOneOut => Icons.filter_center_focus_rounded,
        GameId.math => Icons.calculate_rounded,
        GameId.saying => Icons.format_quote_rounded,
        GameId.memory => Icons.psychology_rounded,
        GameId.opposites => Icons.swap_horiz_rounded,
        GameId.sequence => Icons.trending_up_rounded,
        GameId.scramble => Icons.abc_rounded,
        GameId.colours => Icons.palette_rounded,
      };
}

/// Opens [game] at [level]. With [replace] the current game screen is
/// swapped out, so Back always returns to the level list.
Future<void> openGame(BuildContext context, GameId game, Difficulty d, int level,
    {bool replace = false}) {
  final Widget screen = switch (game) {
    GameId.pairs => PairsGameScreen(difficulty: d, level: level),
    GameId.memory => MemoryGameScreen(difficulty: d, level: level),
    GameId.colours => ColoursGameScreen(difficulty: d, level: level),
    GameId.tapOrder => TapOrderGameScreen(difficulty: d, level: level),
    GameId.scramble
        when ProviderScope.containerOf(
          context,
          listen: false,
        ).read(scrambleTypingProvider) =>
      ScrambleTypeScreen(difficulty: d, level: level),
    _ => ChoiceGameScreen(game: game, difficulty: d, level: level),
  };
  final route = MaterialPageRoute<void>(builder: (_) => screen);
  final nav = Navigator.of(context);
  return replace ? nav.pushReplacement(route) : nav.push(route);
}

/// Row of 3 stars.
class StarRow extends StatelessWidget {
  const StarRow(this.stars, {super.key, this.size = 22});
  final int stars;
  final double size;

  @override
  Widget build(BuildContext context) {
    final off = Theme.of(context).colorScheme.outlineVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Icon(i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size, color: i < stars ? starColor : off),
      ],
    );
  }
}

/// Frame shared by all game screens.
class GameScaffold extends StatelessWidget {
  const GameScaffold({
    super.key,
    required this.game,
    required this.difficulty,
    required this.level,
    required this.subtitle,
    required this.children,
    this.mood = EggMood.happy,
    this.bottom,
    this.controller,
  });

  final GameId game;
  final Difficulty difficulty;
  final int level;
  final String subtitle;
  final List<Widget> children;
  final EggMood mood;

  /// Buttons pinned to the bottom of the screen so they never scroll away.
  final Widget? bottom;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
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
        accent: game.color,
        child: SafeArea(
          top: false,
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
            children: [
              GradientHeader(
                title: tr('{difficulty} · Level {level}', {'difficulty': difficulty.label, 'level': level}),
                subtitle: subtitle,
                accent: game.color,
                icon: game.icon,
                mood: mood,
              ),
              const SizedBox(height: 20),
              ...children,
            ],
          ),
        ),
      ),
      bottomNavigationBar: bottom == null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                color: Theme.of(context).scaffoldBackgroundColor,
                child: bottom,
              ),
            ),
    );
  }
}

/// Saves the result, logs it to My day, cheers, and returns the suggestion.
Future<GameSuggestion> finishLevel(
  WidgetRef ref, {
  required GameId game,
  required Difficulty difficulty,
  required int level,
  required int stars,
  required int score,
}) async {
  final suggestion =
      await ref.read(gameProgressProvider.notifier).record(game, difficulty, level, stars);
  await ref.read(eventLoggerProvider).log(
        EventType.activity,
        // Stored text: kept in English.
        '${game.englishLabel}: ${difficulty.englishLabel} level $level',
        confidence: score / 100,
        meta: {
          'kind': 'game',
          'game': game.name,
          'difficulty': difficulty.name,
          'level': level,
          'stars': stars,
          'score': score,
        },
      );
  if (stars >= 1) {
    ref.read(robotControllerProvider.notifier).send(RobotCommand.wiggle);
  }
  ref.read(speechProvider.notifier).say(switch (stars) {
    3 => tr('Perfect! Three stars!'),
    2 => tr('Great job! Two stars.'),
    1 => tr('Well done! You passed this level.'),
    _ => tr('Good try! Let\'s have another go.'),
  });
  return suggestion;
}

/// Result card shown at the end of every game.
class GameResultView extends ConsumerWidget {
  const GameResultView({
    super.key,
    required this.game,
    required this.difficulty,
    required this.level,
    required this.stars,
    required this.summary,
    required this.suggestion,
    this.details = const [],
  });

  final GameId game;
  final Difficulty difficulty;
  final int level;
  final int stars;
  final String summary;
  final GameSuggestion? suggestion;
  final List<Widget> details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final c = game.color;
    final passed = stars >= 1;
    final isLast = level >= levelsPerDifficulty;
    final title = switch (stars) {
      3 => tr('Perfect!'),
      2 => tr('Great job!'),
      1 => tr('Well done!'),
      _ => tr('Good try!'),
    };

    final String news;
    if (!passed) {
      news = tr('Get half right to pass. You can try as many times as you like.');
    } else if (!isLast) {
      news = tr('Level {level} is open now!', {'level': level + 1});
    } else {
      news = difficulty.harder == null
          ? tr('You finished every Expert level. Amazing!')
          : difficulty == Difficulty.hard
          ? tr('You finished all Hard levels! Expert is open now.')
          : difficulty == Difficulty.easy
          ? tr('You finished all Easy levels!')
          : tr('You finished all Medium levels!');
    }

    final easier = difficulty.easier;
    final harder = difficulty.harder;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: EggMascot(size: 96, mood: passed ? EggMood.happy : EggMood.neutral)),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 6),
            Center(child: StarRow(stars, size: 60)),
            const SizedBox(height: 6),
            Text(summary, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(news, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            ),
            const SizedBox(height: 18),
            if (suggestion == GameSuggestion.tryEasier && easier != null) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
                onPressed: () => _switchTo(context, ref, easier),
                icon: const Icon(Icons.south_rounded),
                label: Text(tr('Try {difficulty} instead', {'difficulty': easier.label})),
              ),
              const SizedBox(height: 10),
            ],
            if (suggestion == GameSuggestion.tryHarder && harder != null) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
                onPressed: () => _switchTo(context, ref, harder),
                icon: const Icon(Icons.north_rounded),
                label: Text(tr('Ready for {difficulty}?', {'difficulty': harder.label})),
              ),
              const SizedBox(height: 10),
            ],
            if (passed && !isLast) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
                onPressed: () => openGame(context, game, difficulty, level + 1, replace: true),
                icon: const Icon(Icons.arrow_forward_rounded, size: 30),
                label: Text(tr('Next level')),
              ),
              const SizedBox(height: 10),
            ],
            if (passed && isLast && harder != null && suggestion != GameSuggestion.tryHarder) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
                onPressed: () => _switchTo(context, ref, harder),
                icon: const Icon(Icons.north_rounded),
                label: Text(tr('Try {difficulty}', {'difficulty': harder.label})),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              onPressed: () => openGame(context, game, difficulty, level, replace: true),
              icon: const Icon(Icons.replay_rounded),
              label: Text(tr('Play again')),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Done'), style: const TextStyle(fontSize: 18)),
            ),
            Text(tr('Saved to My day'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ...details,
          ],
        ),
      ),
    );
  }

  Future<void> _switchTo(BuildContext context, WidgetRef ref, Difficulty d) async {
    await ref.read(gameProgressProvider.notifier).chooseDifficulty(game, d);
    final level = ref.read(gameProgressProvider).currentLevel(game, d);
    if (context.mounted) await openGame(context, game, d, level, replace: true);
  }
}
