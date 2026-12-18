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
import 'package:egg_buddy/features/games/choice_game_screen.dart';
import 'package:egg_buddy/features/games/game_content.dart';
import 'package:egg_buddy/features/games/game_generator.dart';
import 'package:egg_buddy/features/games/game_level_page.dart';
import 'package:egg_buddy/features/games/game_models.dart';
import 'package:egg_buddy/features/games/game_progress.dart';
import 'package:egg_buddy/features/games/scramble_type_screen.dart';
import 'package:egg_buddy/features/games/tap_order_game_screen.dart';

class _Logged extends EventLogger {
  _Logged(super.ref);
  final entries = <Map<String, Object?>>[];

  @override
  Future<void> log(
    EventType type,
    String label, {
    double confidence = 1.0,
    EventSource source = EventSource.app,
    Map<String, Object?> meta = const {},
  }) async {
    entries.add(meta);
  }
}

Future<(ProviderContainer, _Logged)> _pump(
  WidgetTester tester,
  Widget home, {
  Map<String, Object> prefs = const {},
}) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('flutter_tts'),
        (_) async => 1,
      );
  SharedPreferences.setMockInitialValues({'voice_on': false, ...prefs});
  final sp = await SharedPreferences.getInstance();
  late _Logged logger;
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      eventLoggerProvider.overrideWith((ref) => logger = _Logged(ref)),
    ],
  );
  addTearDown(container.dispose);
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  container.read(eventLoggerProvider);
  return (container, logger);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  group('harder levels', () {
    test('every difficulty is a step up from the one before', () {
      for (var l = 1; l <= levelsPerDifficulty; l++) {
        for (final d in Difficulty.values.skip(1)) {
          final e = d.easier!;
          expect(
            GameGenerator.roundsFor(d, l),
            greaterThanOrEqualTo(GameGenerator.roundsFor(e, l)),
          );
          expect(
            GameGenerator.pairsFor(d, l),
            greaterThan(GameGenerator.pairsFor(e, l)),
          );
          expect(
            GameGenerator.memoryWordsFor(d, l),
            greaterThan(GameGenerator.memoryWordsFor(e, l)),
          );
          expect(
            GameGenerator.coloursFor(d, l),
            greaterThanOrEqualTo(GameGenerator.coloursFor(e, l)),
          );
        }
      }
      expect(
        GameGenerator.roundsFor(Difficulty.expert, levelsPerDifficulty),
        12,
      );
      expect(GameGenerator.choicesFor(Difficulty.expert), 5);
      expect(
        GameGenerator.coloursFor(Difficulty.expert, levelsPerDifficulty),
        10,
      );
      expect(
        GameGenerator.tilesFor(Difficulty.expert, levelsPerDifficulty),
        20,
      );
    });

    test('Expert opens only after the last Hard level is passed', () {
      var p = const GameProgress();
      expect(p.isDifficultyUnlocked(GameId.quiz, Difficulty.hard), isTrue);
      expect(p.isDifficultyUnlocked(GameId.quiz, Difficulty.expert), isFalse);
      (p, _) = p.record(GameId.quiz, Difficulty.hard, 4, 3);
      expect(p.isDifficultyUnlocked(GameId.quiz, Difficulty.expert), isFalse);
      (p, _) = p.record(GameId.quiz, Difficulty.hard, levelsPerDifficulty, 1);
      expect(p.isDifficultyUnlocked(GameId.quiz, Difficulty.expert), isTrue);
      expect(p.isDifficultyUnlocked(GameId.math, Difficulty.expert), isFalse);
    });

    test('no "Ready for Expert?" while Expert is still locked', () {
      var p = const GameProgress();
      var s = GameSuggestion.none;
      for (var l = 1; l <= 3; l++) {
        (p, s) = p.record(GameId.quiz, Difficulty.hard, l, 3);
      }
      expect(s, GameSuggestion.none);
      var q = const GameProgress();
      for (var l = 1; l <= 3; l++) {
        (q, s) = q.record(GameId.quiz, Difficulty.medium, l, 3);
      }
      expect(s, GameSuggestion.tryHarder);
    });

    test('a saved Expert choice falls back to Hard while locked', () {
      final p = GameProgress.fromJson({
        'difficulty': {'quiz': 'expert'},
      });
      expect(p.difficultyFor(GameId.quiz), Difficulty.hard);
    });

    test('scramble choices look alike from Medium up', () {
      final gen = GameGenerator(random: Random(5));
      for (final d in [Difficulty.medium, Difficulty.hard, Difficulty.expert]) {
        for (final w in GameContent.scrambleWords[d]!) {
          final wrong = gen.scrambleDistractors(w, d);
          expect(wrong.length, GameGenerator.choicesFor(d) - 1);
          expect(wrong, isNot(contains(w)));
          for (final x in wrong) {
            expect(
              (x.length - w.length).abs(),
              lessThanOrEqualTo(2),
              reason: '$w vs $x',
            );
          }
        }
      }
    });

    test('expert math and sequences stay whole and positive', () {
      final gen = GameGenerator(random: Random(11));
      for (var l = 1; l <= levelsPerDifficulty; l++) {
        for (final g in [GameId.math, GameId.sequence]) {
          for (final r in gen.choiceRounds(g, Difficulty.expert, l)) {
            for (final c in r.choices) {
              final n = int.tryParse(c.replaceAll(' baht', ''));
              if (n != null) {
                expect(n, greaterThanOrEqualTo(0), reason: r.prompt);
              }
            }
          }
        }
      }
    });
  });

  testWidgets('level page shows 4 difficulties, Expert locked at first', (
    tester,
  ) async {
    await _pump(tester, const GameLevelPage(game: GameId.quiz));
    for (final d in Difficulty.values) {
      expect(find.byKey(ValueKey('difficulty-${d.name}')), findsOneWidget);
    }
    expect(find.textContaining('Pass Hard first'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('difficulty-expert')));
    expect(find.textContaining('to open Expert'), findsOneWidget);
    expect(find.byKey(const Key('scramble-mode')), findsNothing);
  });

  testWidgets('Word scramble page has a Pick / Type switch that is saved', (
    tester,
  ) async {
    final (c, _) = await _pump(
      tester,
      const GameLevelPage(game: GameId.scramble),
    );
    expect(c.read(scrambleTypingProvider), isFalse);
    await _tap(tester, find.text('Type'));
    expect(c.read(scrambleTypingProvider), isTrue);
    expect(
      c.read(sharedPreferencesProvider).getBool('scramble_typing'),
      isTrue,
    );
  });

  testWidgets('typing mode: tiles, wrong try, hint, keyboard, result', (
    tester,
  ) async {
    final gen = GameGenerator(random: Random(3));
    final words = GameGenerator(random: Random(3))
        .scrambleWords(Difficulty.easy, 1);
    final (_, log) = await _pump(
      tester,
      ScrambleTypeScreen(difficulty: Difficulty.easy, level: 1, generator: gen),
    );
    expect(words.length, 6);

    // Word 1: a wrong guess, then the right word typed on the keyboard.
    await tester.enterText(find.byKey(const Key('type-field')), 'zzz');
    await tester.pump();
    await _tap(tester, find.byKey(const Key('type-check')));
    expect(find.textContaining('Try again'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('type-field')),
      words[0].toLowerCase(),
    );
    await tester.pump();
    await _tap(tester, find.byKey(const Key('type-check')));
    expect(
      find.textContaining('Correct! The word is ${words[0]}'),
      findsOneWidget,
    );
    await _tap(tester, find.byKey(const Key('type-next')));

    // Word 2: built by tapping tiles, after asking for one hint (half a point).
    await _tap(tester, find.byKey(const Key('type-hint')));
    final w = words[1];
    final state = tester.state(find.byType(ScrambleTypeScreen));
    for (var i = 1; i < w.length; i++) {
      // Tap tiles showing the needed letter until one is taken
      // (tapping a used tile does nothing).
      String typed() => tester
          .widget<TextField>(find.byKey(const Key('type-field')))
          .controller!
          .text;
      final before = typed().length;
      for (var t = 0; t < w.length && typed().length == before; t++) {
        final tile = find.byKey(Key('letter-$t'));
        if (find
            .descendant(of: tile, matching: find.text(w[i]))
            .evaluate()
            .isNotEmpty) {
          await _tap(tester, tile);
        }
      }
      expect(typed(), w.substring(0, i + 1));
    }
    expect(state.mounted, isTrue);
    await _tap(tester, find.byKey(const Key('type-check')));
    expect(find.textContaining('half a point'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('type-next')));

    // Words 3-6: two wrong tries shows the answer.
    for (var k = 2; k < words.length; k++) {
      for (var t = 0; t < 2; t++) {
        await tester.enterText(find.byKey(const Key('type-field')), 'q');
        await tester.pump();
        await _tap(tester, find.byKey(const Key('type-check')));
      }
      expect(find.textContaining('The word was ${words[k]}'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('type-next')));
    }
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('1.5 of 6 words'), findsOneWidget);
    expect(log.entries.single['score'], 25);
    expect(log.entries.single['stars'], 0);
  });

  testWidgets('Expert Tap in order moves the tiles once, half way', (
    tester,
  ) async {
    await _pump(
      tester,
      TapOrderGameScreen(
        difficulty: Difficulty.expert,
        level: 1,
        generator: GameGenerator(random: Random(2)),
      ),
    );
    final order = GameGenerator.tapOrder(Difficulty.expert, 16);
    Offset at(String l) => tester.getCenter(find.byKey(Key('tile-$l')));
    final before = {for (final l in order) l: at(l)};
    for (final l in order.take(8)) {
      await _tap(tester, find.byKey(Key('tile-$l')));
    }
    expect(find.textContaining('The tiles moved'), findsOneWidget);
    final moved = order.where((l) => at(l) != before[l]).length;
    expect(moved, greaterThan(0));
    for (final l in order.skip(8)) {
      await _tap(tester, find.byKey(Key('tile-$l')));
    }
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Perfect!'), findsOneWidget);
  });

  testWidgets('leaving a game screen stops the voice without errors', (
    tester,
  ) async {
    await _pump(
      tester,
      ChoiceGameScreen(game: GameId.quiz, difficulty: Difficulty.easy, level: 1),
    );
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
