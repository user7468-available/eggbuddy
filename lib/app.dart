import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/i18n.dart';
import 'core/settings_controller.dart';
import 'core/theme.dart';
import 'core/widgets/egg_crack_splash.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_shell.dart';

class EggBuddyApp extends ConsumerWidget {
  const EggBuddyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(languageProvider);
    return MaterialApp(
      title: 'EggBuddy',
      locale: lang.locale,
      supportedLocales: [for (final l in AppLanguage.values) l.locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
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

class _AuthGate extends ConsumerStatefulWidget {
  const _AuthGate();

  @override
  ConsumerState<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<_AuthGate> {
  /// The egg-cracking intro always plays once at start-up, even when the
  /// saved login loads instantly; after that the app moves on as soon as
  /// the login state is known.
  bool _introDone = false;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final Widget child;
    if (!_introDone || auth.isLoading) {
      child = EggCrackSplash(
        key: const ValueKey('splash'),
        onDone: () => setState(() => _introDone = true),
      );
    } else {
      child = auth.when(
        data: (user) => user == null
            ? const LoginScreen(key: ValueKey('login'))
            : const HomeShell(key: ValueKey('home')),
        loading: () => const SizedBox.shrink(),
        error: (_, _) => const LoginScreen(key: ValueKey('login')),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: child,
    );
  }
}
