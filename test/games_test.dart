import 'dart:convert';
import 'dart:math';

import 'package:egg_buddy/features/games/game_content.dart';
import 'package:egg_buddy/features/games/game_generator.dart';
import 'package:egg_buddy/features/games/game_level_page.dart';
import 'package:egg_buddy/features/games/game_models.dart';
import 'package:egg_buddy/features/games/game_progress.dart';
import 'package:flutter_test/flutter_test.dart';

const choiceGames = [
  GameId.quiz,
  GameId.oddOneOut,
  GameId.math,
  GameId.saying,
  GameId.opposites,
  GameId.sequence,
  GameId.scramble,
];

void main() {
  group('content', () {
    void checkBank(String name, Map<Difficulty, List<QuizItem>> bank) {
      for (final d in Difficulty.values) {
        final items = bank[d]!;
        expect(items.length, greaterThanOrEqualTo(GameGenerator.roundsFor(d, levelsPerDifficulty)),
            reason: '$name ${d.name} needs enough items for the longest level');
        expect(items.map((q) => q.question).toSet().length, items.length,
            reason: '$name ${d.name} has a repeated question');
        for (final q in items) {
          expect(q.wrong.length, greaterThanOrEqualTo(GameGenerator.choicesFor(d) - 1),
              reason: q.question);
          expect(q.wrong, isNot(contains(q.answer)), reason: q.question);
          expect(q.wrong.toSet().length, q.wrong.length, reason: q.question);
        }
      }
    }

    test('quiz, sayings and opposites banks are valid', () {
      checkBank('quiz', GameContent.quiz);
      checkBank('sayings', GameContent.sayings);
      checkBank('opposites', GameContent.opposites);
    });

    test('odd-one-out words belong to exactly one group', () {
      final seen = <String, String>{};
      GameContent.groups.forEach((key, g) {
        expect(g.items.length, greaterThanOrEqualTo(3), reason: key);
        for (final w in g.items) {
          expect(seen[w], isNull, reason: '$w is in both ${seen[w]} and $key');
          seen[w] = key;
        }
      });
      for (final pair in GameContent.closeGroups) {
        for (final k in pair) {
          expect(GameContent.groups.containsKey(k), isTrue, reason: k);
        }
      }
    });

    test('word lists have no repeats', () {
      expect(GameContent.memoryWords.toSet().length, GameContent.memoryWords.length);
      final all = [for (final l in GameContent.scrambleWords.values) ...l];
      expect(all.toSet().length, all.length);
      final cards = [for (final g in GameContent.pairGroups.values) ...g.map((c) => c.name)];
      expect(cards.toSet().length, cards.length);
    });
  });

  group('generator', () {
    test('every multiple-choice level is valid for many seeds', () {
      for (var seed = 0; seed < 40; seed++) {
        final gen = GameGenerator(random: Random(seed));
        for (final game in choiceGames) {
          for (final d in Difficulty.values) {
            for (var level = 1; level <= levelsPerDifficulty; level++) {
              final rounds = gen.choiceRounds(game, d, level);
              final where = '${game.name} ${d.name} L$level seed $seed';
              expect(rounds.length, GameGenerator.roundsFor(d, level), reason: where);
              String id(ChoiceRound r) =>
                  game == GameId.oddOneOut ? r.answer : r.prompt;
              expect(rounds.map(id).toSet().length, rounds.length,
                  reason: '$where repeats a question');
              for (final r in rounds) {
                expect(r.choices.length, GameGenerator.choicesFor(d), reason: '$where ${r.prompt}');
                expect(r.choices.toSet().length, r.choices.length,
                    reason: '$where duplicate choice ${r.choices}');
                expect(r.choices.where((c) => c == r.answer).length, 1,
                    reason: '$where ${r.prompt}');
                if (game == GameId.math || game == GameId.sequence) {
                  for (final c in r.choices) {
                    final n = int.tryParse(c.replaceAll(' baht', ''));
                    if (n != null) expect(n, greaterThanOrEqualTo(0), reason: where);
                  }
                }
              }
            }
          }
        }
      }
    });

    test('math answers are right', () {
      final gen = GameGenerator(random: Random(7));
      for (final d in Difficulty.values) {
        for (var level = 1; level <= levelsPerDifficulty; level++) {
          for (final r in gen.choiceRounds(GameId.math, d, level)) {
            final p = r.prompt;
            final two = RegExp(r'^(\d+) ([+×]) (\d+) ([+−]) (\d+) = \?$').firstMatch(p);
            final one = RegExp(r'^(\d+) ([+−×÷]) (\d+) = \?$').firstMatch(p);
            final int want;
            if (two != null) {
              final a = int.parse(two.group(1)!), b = int.parse(two.group(3)!);
              final c = int.parse(two.group(5)!);
              final ab = two.group(2) == '+' ? a + b : a * b;
              want = two.group(4) == '+' ? ab + c : ab - c;
            } else if (one != null) {
              final a = int.parse(one.group(1)!), b = int.parse(one.group(3)!);
              want = switch (one.group(2)) {
                '+' => a + b,
                '−' => a - b,
                '÷' => a ~/ b,
                _ => a * b,
              };
              if (one.group(2) == '÷') expect(a % b, 0, reason: p);
            } else if (p.contains('500 baht')) {
              final costs = RegExp(r'for (\d+) baht').allMatches(p).map((m) => int.parse(m.group(1)!));
              expect(r.answer, '${500 - costs.reduce((x, y) => x + y)} baht', reason: p);
              continue;
            } else {
              final cost = int.parse(RegExp(r'costs (\d+) baht').firstMatch(p)!.group(1)!);
              expect(r.answer, '${100 - cost} baht');
              continue;
            }
            expect(want, greaterThanOrEqualTo(0), reason: p);
            expect(r.answer, '$want', reason: p);
            if (d == Difficulty.easy) expect(want, lessThanOrEqualTo(15));
          }
        }
      }
    });

    test('number sequences are consistent', () {
      final gen = GameGenerator(random: Random(3));
      for (final d in Difficulty.values) {
        for (var i = 0; i < 30; i++) {
          for (final r in gen.choiceRounds(GameId.sequence, d, levelsPerDifficulty)) {
            expect(r.prompt.startsWith('What comes next?') || r.prompt.startsWith('Which '),
                isTrue);
          }
        }
      }
      // A known pattern: counting up by one.
      final easy = GameGenerator(random: Random(1)).choiceRounds(GameId.sequence, Difficulty.easy, 1);
      for (final r in easy.where((r) => r.prompt.startsWith('What comes next?'))) {
        final nums = RegExp(r'\d+').allMatches(r.prompt).map((m) => int.parse(m.group(0)!)).toList();
        final step = nums[1] - nums[0];
        expect(nums[2] - nums[1], step);
        expect(int.parse(r.answer), nums.last + step);
      }
    });

    test('scramble never shows the word itself', () {
      final gen = GameGenerator(random: Random(5));
      for (final d in Difficulty.values) {
        for (final r in gen.choiceRounds(GameId.scramble, d, levelsPerDifficulty)) {
          final letters = r.prompt.split('\n').last.replaceAll(' ', '');
          expect(letters, isNot(r.answer));
          expect((letters.split('')..sort()).join(), (r.answer.split('')..sort()).join());
        }
      }
    });

    test('pairs deck has every card twice and the right size', () {
      for (var seed = 0; seed < 20; seed++) {
        final gen = GameGenerator(random: Random(seed));
        for (final d in Difficulty.values) {
          for (var level = 1; level <= levelsPerDifficulty; level++) {
            final deck = gen.pairsDeck(d, level);
            expect(deck.length, GameGenerator.pairsFor(d, level) * 2);
            final counts = <String, int>{};
            for (final c in deck) {
              counts[c.name] = (counts[c.name] ?? 0) + 1;
            }
            expect(counts.values.every((v) => v == 2), isTrue);
          }
        }
      }
    });

    test('memory and colour sets have the right size', () {
      final gen = GameGenerator(random: Random(2));
      for (final d in Difficulty.values) {
        for (var level = 1; level <= levelsPerDifficulty; level++) {
          final m = gen.memorySet(d, level);
          expect(m.words.length, GameGenerator.memoryWordsFor(d, level));
          expect(m.distractors.length, m.words.length);
          expect(m.words.toSet().intersection(m.distractors.toSet()), isEmpty);
          final seq = gen.colourSequence(d, level);
          expect(seq.length, GameGenerator.coloursFor(d, level));
          expect(seq.every((v) => v >= 0 && v < 4), isTrue);
        }
      }
    });

    test('levels never get easier as they go up', () {
      for (final d in Difficulty.values) {
        for (var l = 2; l <= levelsPerDifficulty; l++) {
          expect(GameGenerator.pairsFor(d, l), greaterThanOrEqualTo(GameGenerator.pairsFor(d, l - 1)));
          expect(GameGenerator.memoryWordsFor(d, l),
              greaterThanOrEqualTo(GameGenerator.memoryWordsFor(d, l - 1)));
          expect(GameGenerator.coloursFor(d, l),
              greaterThanOrEqualTo(GameGenerator.coloursFor(d, l - 1)));
        }
      }
    });

    test('every game and difficulty has a description', () {
      for (final g in GameId.values) {
        for (final d in Difficulty.values) {
          expect(describeDifficulty(g, d), isNotEmpty);
        }
      }
    });
  });

  group('stars and progress', () {
    test('stars from percent', () {
      expect(starsForPercent(0), 0);
      expect(starsForPercent(49), 0);
      expect(starsForPercent(50), 1);
      expect(starsForPercent(79), 1);
      expect(starsForPercent(80), 2);
      expect(starsForPercent(99), 2);
      expect(starsForPercent(100), 3);
    });

    test('pairs stars from turns', () {
      expect(starsForPairs(pairs: 6, turns: 6), 3);
      expect(starsForPairs(pairs: 6, turns: 9), 3);
      expect(starsForPairs(pairs: 6, turns: 10), 2);
      expect(starsForPairs(pairs: 6, turns: 14), 2);
      expect(starsForPairs(pairs: 6, turns: 15), 1);
      expect(pairsPercent(pairs: 6, turns: 12), 50);
    });

    test('unlocking and current level', () {
      var p = const GameProgress();
      expect(p.isUnlocked(GameId.quiz, Difficulty.easy, 1), isTrue);
      expect(p.isUnlocked(GameId.quiz, Difficulty.easy, 2), isFalse);
      expect(p.currentLevel(GameId.quiz, Difficulty.easy), 1);

      (p, _) = p.record(GameId.quiz, Difficulty.easy, 1, 0);
      expect(p.isUnlocked(GameId.quiz, Difficulty.easy, 2), isFalse);
      (p, _) = p.record(GameId.quiz, Difficulty.easy, 1, 2);
      expect(p.isUnlocked(GameId.quiz, Difficulty.easy, 2), isTrue);
      expect(p.currentLevel(GameId.quiz, Difficulty.easy), 2);
      // A worse replay keeps the best score.
      (p, _) = p.record(GameId.quiz, Difficulty.easy, 1, 1);
      expect(p.starsFor(GameId.quiz, Difficulty.easy, 1), 2);
      // Other games and difficulties are separate.
      expect(p.isUnlocked(GameId.quiz, Difficulty.medium, 2), isFalse);
      expect(p.isUnlocked(GameId.math, Difficulty.easy, 2), isFalse);
      expect(p.lastGame, GameId.quiz);
    });

    test('current level stays on the last level when all are passed', () {
      var p = const GameProgress();
      for (var l = 1; l <= levelsPerDifficulty; l++) {
        (p, _) = p.record(GameId.math, Difficulty.easy, l, 1);
      }
      expect(p.currentLevel(GameId.math, Difficulty.easy), levelsPerDifficulty);
      expect(p.totalStars(GameId.math, Difficulty.easy), levelsPerDifficulty);
    });

    test('suggests easier after two fails, harder after three perfects', () {
      var p = const GameProgress();
      GameSuggestion s;
      (p, s) = p.record(GameId.quiz, Difficulty.medium, 1, 0);
      expect(s, GameSuggestion.none);
      (p, s) = p.record(GameId.quiz, Difficulty.medium, 1, 0);
      expect(s, GameSuggestion.tryEasier);
      // Easy has nothing easier.
      (p, s) = p.record(GameId.quiz, Difficulty.easy, 1, 0);
      (p, s) = p.record(GameId.quiz, Difficulty.easy, 1, 0);
      expect(s, GameSuggestion.none);

      for (var i = 1; i <= 2; i++) {
        (p, s) = p.record(GameId.math, Difficulty.easy, i, 3);
        expect(s, GameSuggestion.none);
      }
      (p, s) = p.record(GameId.math, Difficulty.easy, 3, 3);
      expect(s, GameSuggestion.tryHarder);
      // A 2-star level breaks the streak.
      (p, s) = p.record(GameId.math, Difficulty.easy, 4, 3);
      (p, s) = p.record(GameId.math, Difficulty.easy, 4, 2);
      (p, s) = p.record(GameId.math, Difficulty.easy, 5, 3);
      expect(s, GameSuggestion.none);
    });

    test('progress survives a JSON round trip and bad data', () {
      var p = const GameProgress();
      (p, _) = p.record(GameId.pairs, Difficulty.hard, 1, 3);
      p = p.withDifficulty(GameId.quiz, Difficulty.medium);
      final back = GameProgress.fromJson(jsonDecode(jsonEncode(p.toJson())));
      expect(back.starsFor(GameId.pairs, Difficulty.hard, 1), 3);
      expect(back.difficultyFor(GameId.quiz), Difficulty.medium);
      expect(back.difficultyFor(GameId.math), Difficulty.easy);
      expect(back.lastGame, GameId.pairs);

      expect(GameProgress.fromJson('nonsense').stars, isEmpty);
      expect(GameProgress.fromJson({'stars': {'quiz.easy.1': 9}, 'difficulty': {'quiz': 'x'}})
          .starsFor(GameId.quiz, Difficulty.easy, 1), 3);
    });
  });
}
