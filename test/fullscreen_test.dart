import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:egg_buddy/core/theme.dart';
import 'package:egg_buddy/data/providers.dart';
import 'package:egg_buddy/features/games/game_models.dart';
import 'package:egg_buddy/features/games/game_progress.dart';
import 'package:egg_buddy/features/robot/fullscreen_kit.dart';

Future<ProviderContainer> _pump(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(theme: AppTheme.light(), home: home),
  ));
  return container;
}

void main() {
  testWidgets('full screen shows movement buttons, speed and a way out',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var reset = 0;
    await _pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => openFullScreen(
                context,
                CameraFullScreen(
                  picture: const ColoredBox(color: Colors.blueGrey),
                  actions: [
                    OverlayButton(
                        icon: Icons.refresh_rounded,
                        label: 'Reset',
                        onPressed: () => reset++),
                  ],
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    for (final label in ['Forward', 'Back', 'Left', 'Right', 'STOP']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.byType(SpeedChip), findsOneWidget);
    // Not connected: buttons are shown but say so.
    expect(find.text('Robot not connected'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    expect(reset, 1);

    await tester.tap(find.byKey(const Key('exit-fullscreen')));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(find.text('Forward'), findsNothing);
  });

  testWidgets('upright full screen hides the movement buttons', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(
      tester,
      const CameraFullScreen(
        picture: ColoredBox(color: Colors.blueGrey),
        actions: [
          OverlayButton(icon: Icons.stop_rounded, label: 'Stop', onPressed: null),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull); // no overflow
    // Upright: no movement buttons over the picture, just a hint.
    expect(find.text('Forward'), findsNothing);
    expect(find.byKey(const Key('turn-to-drive')), findsOneWidget);
  });

  testWidgets('reset clears game stars', (tester) async {
    final c = await _pump(tester, const SizedBox());
    await c
        .read(gameProgressProvider.notifier)
        .record(GameId.values.first, Difficulty.values.first, 1, 3);
    expect(c.read(gameProgressProvider).stars, isNotEmpty);
    await c.read(gameProgressProvider.notifier).resetAll();
    expect(c.read(gameProgressProvider).stars, isEmpty);
    expect(c.read(gameProgressProvider).lastGame, isNull);
  });
}
