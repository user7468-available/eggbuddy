import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:egg_buddy/core/settings_controller.dart';
import 'package:egg_buddy/core/theme.dart';
import 'package:egg_buddy/core/widgets/egg_crack_splash.dart';
import 'package:egg_buddy/core/widgets/theme_toggle.dart';
import 'package:egg_buddy/data/providers.dart';

void main() {
  testWidgets('egg-crack splash plays through and reports done',
      (tester) async {
    var done = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: EggCrackSplash(onDone: () => done = true),
    ));
    // Every stage of the animation paints without errors.
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(find.text('EggBuddy is hatching'), findsOneWidget);
  });

  testWidgets('theme button switches light <-> black and saves it',
      (tester) async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'light'});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ref.watch(themeModeProvider),
          home: const Scaffold(body: Center(child: ThemeToggleButton())),
        ),
      ),
    ));
    expect(find.byIcon(Icons.dark_mode_rounded), findsOneWidget);

    await tester.tap(find.byType(ThemeToggleButton));
    await tester.pumpAndSettle();
    expect(prefs.getString('theme_mode'), 'dark');
    expect(find.byIcon(Icons.light_mode_rounded), findsOneWidget);
    final bg = tester
        .widget<Scaffold>(find.byType(Scaffold))
        .backgroundColor;
    expect(bg, isNull); // comes from the theme…
    expect(AppTheme.dark().scaffoldBackgroundColor, const Color(0xFF000000));

    await tester.tap(find.byType(ThemeToggleButton));
    await tester.pumpAndSettle();
    expect(prefs.getString('theme_mode'), 'light');
  });
}
