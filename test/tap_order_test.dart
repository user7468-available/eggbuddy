import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:egg_buddy/core/theme.dart';
import 'package:egg_buddy/data/event_logger.dart';
import 'package:egg_buddy/data/models/detection_event.dart';
import 'package:egg_buddy/data/providers.dart';
import 'package:egg_buddy/features/games/game_generator.dart';
import 'package:egg_buddy/features/games/game_models.dart';
import 'package:egg_buddy/features/games/game_progress.dart';
import 'package:egg_buddy/features/games/tap_order_game_screen.dart';

class _Logged extends EventLogger {
  _Logged(super.ref);
  final entries = <Map<String, Object?>>[];

  @override
  Future<void> log(EventType type, String label,
      {double confidence = 1.0,
      EventSource source = EventSource.app,
      Map<String, Object?> meta = const {}}) async {
    entries.add(meta);
  }
}

Future<(ProviderContainer, _Logged)> _pump(
    WidgetTester tester, Difficulty d, int level) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'), (_) async => 1);
  SharedPreferences.setMockInitialValues({'voice_on': false});
  final prefs = await SharedPreferences.getInstance();
  late _Logged logger;
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    eventLoggerProvider.overrideWith((ref) => logger = _Logged(ref)),
  ]);
  addTearDown(container.dispose);
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: AppTheme.light(),
      home: TapOrderGameScreen(
          difficulty: d, level: level, generator: GameGenerator(random: Random(7))),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 600));
  container.read(eventLoggerProvider);
  return (container, logger);
}

Future<void> _tapTile(WidgetTester tester, String label) async {
  final f = find.byKey(Key('tile-$label'));
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump();
}

void main() {
  group('Tap in order rules', () {
    test('boards grow with the level and never shrink', () {
      for (final d in Difficulty.values) {
        for (var l = 2; l <= levelsPerDifficulty; l++) {
          expect(GameGenerator.tilesFor(d, l),
              greaterThanOrEqualTo(GameGenerator.tilesFor(d, l - 1)));
        }
      }
      expect(GameGenerator.tilesFor(Difficulty.easy, 1), 6);
      expect(GameGenerator.tilesFor(Difficulty.medium, levelsPerDifficulty), 16);
    });

    test('easy and medium are numbers, hard mixes numbers and letters', () {
      expect(GameGenerator.tapOrder(Difficulty.easy, 6),
          ['1', '2', '3', '4', '5', '6']);
      expect(GameGenerator.tapOrder(Difficulty.hard, 6),
          ['1', 'A', '2', 'B', '3', 'C']);
      expect(GameGenerator.tapOrder(Difficulty.hard, 16).last, 'H');
    });

    test('the board holds every label once', () {
      final gen = GameGenerator(random: Random(1));
      for (final d in Difficulty.values) {
        for (var l = 1; l <= levelsPerDifficulty; l++) {
          final board = gen.tapBoard(d, l);
          final order = GameGenerator.tapOrder(d, board.length);
          expect(board.toSet(), order.toSet());
          expect(board.length, order.length);
        }
      }
    });

    test('stars come from wrong taps only', () {
      expect(starsForTapOrder(0), 3);
      expect(starsForTapOrder(1), 2);
      expect(starsForTapOrder(3), 2);
      expect(starsForTapOrder(4), 1);
      expect(starsForTapOrder(40), 1);
      expect(tapOrderPercent(tiles: 9, mistakes: 0), 100);
      expect(tapOrderPercent(tiles: 9, mistakes: 3), 75);
    });

    test('Tap in order is first on the Play tab', () {
      expect(GameId.values.first, GameId.tapOrder);
    });
  });

  testWidgets('tapping 1 to 6 in order with no mistakes earns 3 stars',
      (tester) async {
    final (container, logger) = await _pump(tester, Difficulty.easy, 1);
    expect(find.text('Start with'), findsOneWidget);
    for (var i = 1; i <= 6; i++) {
      await _tapTile(tester, '$i');
    }
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Perfect!'), findsOneWidget);
    expect(find.textContaining('no wrong taps'), findsOneWidget);
    expect(
        container
            .read(gameProgressProvider)
            .totalStars(GameId.tapOrder, Difficulty.easy),
        3);
    expect(logger.entries.single['game'], 'tapOrder');
    expect(logger.entries.single['score'], 100);
  });

  testWidgets('wrong taps count, and after two the right tile is the hint',
      (tester) async {
    await _pump(tester, Difficulty.easy, 1);
    await _tapTile(tester, '1');
    await _tapTile(tester, '5'); // wrong: next is 2
    expect(find.textContaining('Not that one'), findsOneWidget);
    await _tapTile(tester, '1'); // already done: ignored, not a mistake
    await _tapTile(tester, '4'); // second wrong
    expect(find.textContaining('it is glowing'), findsOneWidget);
    final hint = tester.widget<AnimatedContainer>(find.descendant(
        of: find.byKey(const Key('tile-2')),
        matching: find.byType(AnimatedContainer)));
    expect((hint.decoration! as BoxDecoration).border!.top.color,
        EggColors.yolk);
    for (var i = 2; i <= 6; i++) {
      await _tapTile(tester, '$i');
    }
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('2 wrong taps'), findsOneWidget);
    expect(find.text('Great job!'), findsOneWidget);
  });

  testWidgets('hard goes 1, A, 2, B… (8 tiles on level 1)', (tester) async {
    await _pump(tester, Difficulty.hard, 1);
    for (final l in ['1', 'A', '2']) {
      await _tapTile(tester, l);
    }
    await _tapTile(tester, '3'); // wrong: B comes before 3
    expect(find.textContaining('Look for B'), findsOneWidget);
    for (final l in ['B', '3', 'C', '4', 'D']) {
      await _tapTile(tester, l);
    }
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('1 wrong tap'), findsOneWidget);
  });
}

