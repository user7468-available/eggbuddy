import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n.dart';
import '../settings_controller.dart';

/// One-tap switch between the light and the black theme.
///
/// Shows a moon in the light theme (tap for black) and a sun in the black
/// theme (tap for light). The choice is saved, so the app opens in it next
/// time. "Auto" (follow the phone) stays available in Settings.
class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: isDark ? tr('Switch to light theme') : tr('Switch to black theme'),
      child: Material(
        color: scheme.surfaceContainerHigh,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => ref
              .read(themeModeProvider.notifier)
              .set(isDark ? ThemeMode.light : ThemeMode.dark),
          child: SizedBox(
            width: 56,
            height: 56,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, anim) => RotationTransition(
                turns: Tween(begin: 0.75, end: 1.0).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                key: ValueKey(isDark),
                size: 28,
                color: isDark ? EggColorsSun.sun : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sun colour for the toggle icon in the black theme.
abstract final class EggColorsSun {
  static const sun = Color(0xFFFFC233);
}
