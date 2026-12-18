import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:egg_buddy/core/i18n.dart';
import 'package:egg_buddy/core/theme.dart';
import 'package:egg_buddy/data/providers.dart';
import 'package:egg_buddy/features/home/home_shell.dart';

void main() {
  tearDown(() => appLanguage = AppLanguage.en);

  testWidgets('Settings switches the app between English and Thai, and saves it', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
    SharedPreferences.setMockInitialValues({'voice_on': false, 'app_language': 'en'});
    final sp = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(sp)]);
    addTearDown(c.dispose);
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Consumer(
          builder: (context, ref, _) => Scaffold(
            body: Center(
              child: FilledButton(
                  onPressed: () => showSettingsSheet(context, ref), child: const Text('open')),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    // Only English and Thai are offered.
    expect(AppLanguage.values, [AppLanguage.en, AppLanguage.th]);

    await tester.tap(find.text('ไทย'));
    await tester.pumpAndSettle();
    expect(appLanguage, AppLanguage.th);
    expect(sp.getString('app_language'), 'th');
    expect(find.text(stringsThFor('Settings')), findsOneWidget);
    expect(find.text('Settings'), findsNothing);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(appLanguage, AppLanguage.en);
    expect(find.text('Settings'), findsOneWidget);
  });

  test('first start follows the phone: Thai phone → Thai, anything else → English', () {
    expect(AppLanguage.fromLocale(const Locale('th', 'TH')), AppLanguage.th);
    expect(AppLanguage.fromLocale(const Locale('zh', 'CN')), AppLanguage.en);
    expect(AppLanguage.fromLocale(const Locale('en', 'GB')), AppLanguage.en);
  });
}

String stringsThFor(String en) => translations[AppLanguage.th]![en]!;
