import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../data/models/activity.dart';
import '../home/home_shell.dart';
import '../games/game_level_page.dart';
import '../games/game_models.dart';
import '../games/game_progress.dart';
import '../games/game_ui.dart';
import 'activities_controller.dart';
import 'play_screens.dart';

extension ActivityKindStyle on ActivityKind {
  Color get color => switch (this) {
        ActivityKind.question => EggColors.coral,
        ActivityKind.memory => EggColors.lavender,
        ActivityKind.exercise => EggColors.leaf,
      };

  IconData get icon => switch (this) {
        ActivityKind.question => Icons.chat_bubble_rounded,
        ActivityKind.memory => Icons.psychology_rounded,
        ActivityKind.exercise => Icons.self_improvement_rounded,
      };
}

class ActivitiesPage extends ConsumerWidget {
  const ActivitiesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(activitiesProvider);
    final ctrl = ref.read(activitiesProvider.notifier);
    final theme = Theme.of(context);
    final p = plan.value;
    final progress = ref.watch(gameProgressProvider);

    return PageScaffold(
      title: 'Play',
      header: GradientHeader(
        title: 'Let\'s play',
        subtitle: p?.greeting ?? 'Picking something nice for you…',
        accent: EggColors.activities,
        mood: plan.isLoading ? EggMood.neutral : EggMood.happy,
        trailing: p == null
            ? null
            : StatusPill(
                label: p.source == ActivitySource.ai ? 'Picked by Gemini AI' : 'Offline picks',
                icon: p.source == ActivitySource.ai
                    ? Icons.auto_awesome_rounded
                    : Icons.cloud_off_rounded,
                color: Colors.white,
              ),
      ),
      children: [
        if (p?.notice != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, size: 26),
                const SizedBox(width: 10),
                Expanded(child: Text(p!.notice!, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            const Expanded(child: SectionTitle('Picked for you', color: EggColors.activities)),
            IconButton.filledTonal(
              iconSize: 28,
              tooltip: 'New ideas',
              onPressed: plan.isLoading ? null : ctrl.refresh,
              icon: plan.isLoading
                  ? const SizedBox(
                      width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3))
                  : const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        if (progress.lastGame != null) ...[
          _ContinueTile(game: progress.lastGame!, progress: progress),
          const SizedBox(height: 14),
        ],
        if (p == null && plan.isLoading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (p != null)
          for (final a in p.activities) ...[
            _ActivityTile(activity: a),
            const SizedBox(height: 14),
          ],
        const SizedBox(height: 10),
        Row(
          children: [
            const Expanded(
                child: SectionTitle('Brain games', color: EggColors.activities)),
            TextButton.icon(
              key: const Key('reset-games'),
              onPressed: () => confirmResetGames(context, ref),
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('Reset progress'),
            ),
          ],
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: GameId.values.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            // Fixed height that grows with the phone's text size setting.
            mainAxisExtent: 64 + 96 * MediaQuery.textScalerOf(context).scale(1),
          ),
          itemBuilder: (_, i) => _GameCard(game: GameId.values[i]),
        ),
        const SizedBox(height: 20),
        const SectionTitle('Talk and move', color: EggColors.activities),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.15,
          children: const [
            _QuickPick(kind: ActivityKind.question),
            _QuickPick(kind: ActivityKind.exercise),
          ],
        ),
      ],
    );
  }
}

/// Asks first, then clears all game stars and levels.
Future<void> confirmResetGames(BuildContext context, WidgetRef ref) async {
  final scheme = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Start the games again?'),
      content: const Text(
          'All stars and levels go back to the start. This can\'t be undone.',
          style: TextStyle(fontSize: 18)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: scheme.error, foregroundColor: scheme.onError),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Reset'),
        ),
      ],
    ),
  );
  if (ok == true) {
    await ref.read(gameProgressProvider.notifier).resetAll();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Games reset. Have fun!')));
    }
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.activity});
  final Activity activity;

  @override
  Widget build(BuildContext context) {
    return FeatureTile(
      icon: activity.kind.icon,
      color: activity.kind.color,
      title: activity.title,
      subtitle: '${activity.kind.label} · ${activity.intro}',
      onTap: () => openActivity(context, activity),
    );
  }
}

class _QuickPick extends ConsumerWidget {
  const _QuickPick({required this.kind});
  final ActivityKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = kind.color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () async {
          final a = await ref.read(activitiesProvider.notifier).another(kind);
          if (context.mounted) await openActivity(context, a);
        },
        child: Ink(
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.withValues(alpha: 0.5), width: 1.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: c,
                child: Icon(kind.icon, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  switch (kind) {
                    ActivityKind.question => 'Question',
                    ActivityKind.memory => 'Memory',
                    ActivityKind.exercise => 'Exercise',
                  },
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameCard extends ConsumerWidget {
  const _GameCard({required this.game});
  final GameId game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(gameProgressProvider);
    final d = progress.difficultyFor(game);
    final stars = progress.totalStars(game, d);
    final played = stars > 0 || progress.lastDifficulty.containsKey(game.name);
    final c = game.color;
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '${game.label}, ${d.label} level ${progress.currentLevel(game, d)}',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => GameLevelPage(game: game))),
          child: Ink(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.withValues(alpha: 0.5), width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: c,
                  child: Icon(game.icon, color: Colors.white, size: 26),
                ),
                const SizedBox(height: 8),
                Text(game.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.15)),
                const SizedBox(height: 2),
                Text(
                  played ? '${d.label} · Level ${progress.currentLevel(game, d)}' : 'New',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (played)
                  Text('★ $stars / ${levelsPerDifficulty * 3}',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800, color: starColor)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ContinueTile extends StatelessWidget {
  const _ContinueTile({required this.game, required this.progress});
  final GameId game;
  final GameProgress progress;

  @override
  Widget build(BuildContext context) {
    final d = progress.difficultyFor(game);
    final level = progress.currentLevel(game, d);
    return FeatureTile(
      icon: game.icon,
      color: game.color,
      title: 'Continue: ${game.label}',
      subtitle: '${d.label} · Level $level',
      onTap: () => openGame(context, game, d, level),
    );
  }
}

Future<void> openActivity(BuildContext context, Activity a) {
  final screen = switch (a.kind) {
    ActivityKind.question => QuestionScreen(activity: a),
    ActivityKind.memory => MemoryScreen(activity: a),
    ActivityKind.exercise => ExerciseScreen(activity: a),
  };
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
}
