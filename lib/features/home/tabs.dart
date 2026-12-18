import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../log/log_page.dart';
import '../robot/robot_page.dart';
import '../vision/vision_page.dart';
import '../activities/activities_page.dart';
import 'dashboard_page.dart';

enum HomeTab {
  home(Icons.home_rounded, EggColors.home),
  robot(Icons.smart_toy_rounded, EggColors.robot),
  vision(Icons.visibility_rounded, EggColors.vision),
  log(Icons.insights_rounded, EggColors.log),
  play(Icons.extension_rounded, EggColors.activities);

  const HomeTab(this.icon, this.color);

  /// Tab name, in the current language.
  String get label => switch (this) {
        HomeTab.home => tr('Home'),
        HomeTab.robot => tr('Robot'),
        HomeTab.vision => tr('Vision'),
        HomeTab.log => tr('My day'),
        HomeTab.play => tr('Play'),
      };
  final IconData icon;
  final Color color;

  Widget page() => switch (this) {
        HomeTab.home => const DashboardPage(),
        HomeTab.robot => const RobotPage(),
        HomeTab.vision => const VisionPage(),
        HomeTab.log => const LogPage(),
        HomeTab.play => const ActivitiesPage(),
      };
}
