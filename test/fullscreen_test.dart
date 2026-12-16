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

    for (final k in ['forward', 'back', 'left', 'right', 'stop']) {
      expect(find.byKey(Key('pad-$k')), findsOneWidget, reason: k);
    }
    expect(find.byType(SpeedChip), findsOneWidget);
    // Not connected: buttons are shown but say so.
    expect(find.text('Robot not connected'), findsOneWidget);

    await tester.tap(find.byTooltip('Reset'));
    expect(reset, 1);

    await tester.tap(find.byKey(const Key('exit-fullscreen')));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(find.byKey(const Key('pad-forward')), findsNothing);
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
    expect(find.byKey(const Key('pad-forward')), findsNothing);
    expect(find.byKey(const Key('turn-to-drive')), findsOneWidget);
  });

  testWidgets('phone camera full screen has no movement buttons',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(
      tester,
      CameraFullScreen(
        drive: false,
        picture: const ColoredBox(color: Colors.blueGrey),
        actions: [
          OverlayButton(
              icon: Icons.stop_rounded, label: 'Stop', onPressed: () {}),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('pad-forward')), findsNothing);
    expect(find.byKey(const Key('turn-to-drive')), findsNothing);
    expect(find.byTooltip('Stop'), findsOneWidget);
  });

  testWidgets('tap the picture hides the buttons, tap again shows them',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var taps = 0;
    await _pump(
      tester,
      CameraFullScreen(
        picture: const ColoredBox(color: Colors.blueGrey),
        actions: [
          OverlayButton(
              icon: Icons.refresh_rounded,
              label: 'Reset',
              onPressed: () => taps++),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(422, 195)); // middle of the picture
    await tester.pumpAndSettle();
    // A hidden button doesn't react; the tap lands on the picture and
    // brings the buttons back.
    await tester.tap(find.byTooltip('Reset'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps, 0);
    expect(find.byKey(const Key('exit-fullscreen')), findsOneWidget);
    await tester.tap(find.byTooltip('Reset'));
    expect(taps, 1);
  });

  testWidgets('buttons fade by themselves, not while a finger is down',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var taps = 0;
    await _pump(
      tester,
      CameraFullScreen(
        picture: const ColoredBox(color: Colors.blueGrey),
        actions: [
          OverlayButton(
              icon: Icons.refresh_rounded,
              label: 'Reset',
              onPressed: () => taps++),
        ],
      ),
    );
    expect(find.byKey(const Key('fs-backdrop')), findsOneWidget);
    bool shown() => !tester
        .widget<IgnorePointer>(find
            .ancestor(
                of: find.byTooltip('Reset'),
                matching: find.byType(IgnorePointer))
            .first)
        .ignoring;

    // A finger held down (e.g. on a drive arrow) keeps them up.
    final hold = await tester.startGesture(const Offset(30, 30));
    await tester.pump(const Duration(seconds: 6));
    expect(shown(), isTrue);
    // Slide off before letting go, so it isn't a tap on the picture.
    await hold.moveBy(const Offset(0, 60));
    await hold.up();

    // 4 s after the last touch they fade.
    await tester.pump(const Duration(seconds: 3));
    expect(shown(), isTrue);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(shown(), isFalse);

    // Tap the picture: back again, and usable.
    await tester.tapAt(const Offset(422, 195));
    await tester.pumpAndSettle();
    expect(shown(), isTrue);
    await tester.tap(find.byTooltip('Reset'));
    expect(taps, 1);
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
