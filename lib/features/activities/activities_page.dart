import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../data/models/activity.dart';
import '../home/home_shell.dart';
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
        const SectionTitle('Or choose', color: EggColors.activities),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.85,
          children: [
            for (final k in ActivityKind.values) _QuickPick(kind: k),
          ],
        ),
      ],
    );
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

Future<void> openActivity(BuildContext context, Activity a) {
  final screen = switch (a.kind) {
    ActivityKind.question => QuestionScreen(activity: a),
    ActivityKind.memory => MemoryScreen(activity: a),
    ActivityKind.exercise => ExerciseScreen(activity: a),
  };
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
}
