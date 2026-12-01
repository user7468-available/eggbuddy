import 'package:material_ui/material_ui.dart';

import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import 'home_shell.dart';
import 'tabs.dart';

/// Temporary page for features that are built in later phases.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({super.key, required this.tab});
  final HomeTab tab;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: tab.label,
      header: GradientHeader(
        title: tab.label,
        subtitle: 'Coming soon',
        accent: tab.color,
        icon: tab.icon,
        mood: EggMood.sleepy,
      ),
      children: const [],
    );
  }
}
