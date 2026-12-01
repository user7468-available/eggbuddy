import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../log/log_page.dart';
import '../robot/robot_page.dart';
import '../vision/vision_page.dart';
import 'dashboard_page.dart';
import 'placeholder_page.dart';

enum HomeTab {
  home('Home', Icons.home_rounded, EggColors.home),
  robot('Robot', Icons.smart_toy_rounded, EggColors.robot),
  vision('Vision', Icons.visibility_rounded, EggColors.vision),
  log('My day', Icons.insights_rounded, EggColors.log),
  play('Play', Icons.extension_rounded, EggColors.activities);

  const HomeTab(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;

  Widget page() => switch (this) {
        HomeTab.home => const DashboardPage(),
        HomeTab.robot => const RobotPage(),
        HomeTab.vision => const VisionPage(),
        HomeTab.log => const LogPage(),
        HomeTab.play => const PlaceholderPage(tab: HomeTab.play),
      };
}
