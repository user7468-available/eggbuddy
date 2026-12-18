import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:egg_buddy/core/speech.dart';
import 'package:egg_buddy/core/theme.dart';
import 'package:egg_buddy/core/voice_clips.dart';
import 'package:egg_buddy/data/providers.dart';
import 'package:egg_buddy/features/home/home_shell.dart';

Future<ProviderContainer> _pump(WidgetTester tester, VoiceLibrary lib) async {
  final calls = <MethodCall>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (c) async {
    calls.add(c);
    return 1;
  });
  SharedPreferences.setMockInitialValues({'voice_on': false});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    voiceLibraryProvider.overrideWith((ref) async => lib),
  ]);
  addTearDown(container.dispose);
  await container.read(voiceLibraryProvider.future);
  tester.view.physicalSize = const Size(420, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: NarratorSettingsPanel())),
    ),
  ));
  await tester.pump();
  return container;
}

void main() {
  testWidgets('default is the female EggBuddy voice; Male and Phone are saved', (tester) async {
    final c = await _pump(tester, const VoiceLibrary(total: 10));
    expect(c.read(narratorProvider).recorded, isTrue);
    expect(c.read(narratorProvider).gender, NarratorGender.female);
    expect(find.textContaining('not recorded yet'), findsOneWidget);

    await tester.tap(find.text('Male'));
    await tester.pump();
    expect(c.read(narratorProvider).gender, NarratorGender.male);
    expect(c.read(sharedPreferencesProvider).getString('narrator_gender'), 'male');

    await tester.tap(find.text('Phone'));
    await tester.pump();
    expect(c.read(narratorProvider).recorded, isFalse);
    expect(c.read(sharedPreferencesProvider).getBool('narrator_recorded'), isFalse);
    expect(find.textContaining('built into this phone'), findsOneWidget);

    // Normal speed by default; Slow is saved.
    expect(c.read(narratorProvider).slow, isFalse);
    await tester.tap(find.text('Slow'));
    await tester.pump();
    expect(c.read(narratorProvider).slow, isTrue);
    expect(c.read(sharedPreferencesProvider).getBool('narrator_slow'), isTrue);
  });

  testWidgets('shows how much is recorded and credits ElevenLabs', (tester) async {
    await _pump(
        tester,
        VoiceLibrary(total: 3, clips: {
          NarratorGender.female: {'a', 'b'},
          NarratorGender.male: {'a', 'b', 'c'},
        }));
    expect(find.textContaining('2 of 3 lines recorded'), findsOneWidget);
    expect(find.textContaining('phone voice until it is finished'), findsOneWidget);
    expect(find.textContaining('Voice by ElevenLabs'), findsOneWidget);
    await tester.tap(find.text('Male'));
    await tester.pump();
    expect(find.textContaining('Works offline'), findsOneWidget);
  });
}
