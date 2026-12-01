import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/settings_controller.dart';
import 'core/theme.dart';
import 'core/widgets/egg_mascot.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_shell.dart';

class EggBuddyApp extends ConsumerWidget {
  const EggBuddyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'EggBuddy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      // Readable status-bar icons on screens without an app bar (login).
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: child!,
      ),
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: auth.when(
        data: (user) => user == null
            ? const LoginScreen(key: ValueKey('login'))
            : const HomeShell(key: ValueKey('home')),
        loading: () => const Scaffold(
          key: ValueKey('splash'),
          body: Center(child: EggMascot(size: 140)),
        ),
        error: (_, _) => const LoginScreen(key: ValueKey('login')),
      ),
    );
  }
}
