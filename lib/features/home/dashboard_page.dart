import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings_controller.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../auth/auth_controller.dart';
import 'home_shell.dart';
import 'tabs.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final now = DateTime.now();
    final name = user?.displayName ?? '';
    final go = ref.read(homeTabProvider.notifier).go;

    return PageScaffold(
      title: 'EggBuddy',
      header: GradientHeader(
        title: '${greetingFor(now)},\n$name',
        subtitle: DateFormat('EEEE d MMMM').format(now),
        accent: HomeTab.home.color,
        mood: EggMood.happy,
      ),
      children: [
        const SectionTitle('What would you like to do?'),
        FeatureTile(
          icon: HomeTab.robot.icon,
          color: HomeTab.robot.color,
          title: 'Drive my robot',
          subtitle: 'Connect and move EggBuddy',
          onTap: () => go(HomeTab.robot),
        ),
        const SizedBox(height: 14),
        FeatureTile(
          icon: HomeTab.vision.icon,
          color: HomeTab.vision.color,
          title: 'Exercise and check-in',
          subtitle: 'Count reps, mood, safety watch',
          onTap: () => go(HomeTab.vision),
        ),
        const SizedBox(height: 14),
        FeatureTile(
          icon: HomeTab.play.icon,
          color: HomeTab.play.color,
          title: 'Games and questions',
          subtitle: 'Fun activities picked for you',
          onTap: () => go(HomeTab.play),
        ),
        const SizedBox(height: 14),
        FeatureTile(
          icon: HomeTab.log.icon,
          color: HomeTab.log.color,
          title: 'My day',
          subtitle: 'See today and this week',
          onTap: () => go(HomeTab.log),
        ),
      ],
    );
  }
}
