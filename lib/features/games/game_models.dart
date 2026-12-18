/// Core types for the levelled brain games on the Play tab.
///
/// Every game has four difficulties, each with [levelsPerDifficulty] levels.
/// A level is scored 0-3 stars; 1 star unlocks the next level. Expert opens
/// once the last Hard level is passed.
library;

import '../../core/i18n.dart';

const levelsPerDifficulty = 5;

enum GameId {
  tapOrder('Tap in order', 'Tap the numbers 1, 2, 3… in order.'),
  quiz('Quiz', 'Pick the right answer.'),
  pairs('Match pairs', 'Flip two cards to find a pair.'),
  oddOneOut('Odd one out', 'Find the one that does not belong.'),
  math('Quick math', 'Easy sums, no rush.'),
  saying('Finish the saying', 'Complete the well-known saying.'),
  memory('Memory words', 'Remember the words, then pick them out.'),
  opposites('Opposites', 'Find the word that means the opposite.'),
  sequence('What comes next?', 'Spot the pattern.'),
  scramble('Word scramble', 'Find the word in the mixed-up letters.'),
  colours('Colour sequence', 'Watch the colours light up, then copy them.');

  const GameId(this.englishLabel, this.englishBlurb);

  /// English name, for the saved daily log.
  final String englishLabel;
  final String englishBlurb;

  /// Name shown on screen, in the current language.
  String get label => switch (this) {
        GameId.tapOrder => tr('Tap in order'),
        GameId.quiz => tr('Quiz'),
        GameId.pairs => tr('Match pairs'),
        GameId.oddOneOut => tr('Odd one out'),
        GameId.math => tr('Quick math'),
        GameId.saying => tr('Finish the saying'),
        GameId.memory => tr('Memory words'),
        GameId.opposites => tr('Opposites'),
        GameId.sequence => tr('What comes next?'),
        GameId.scramble => tr('Word scramble'),
        GameId.colours => tr('Colour sequence'),
      };

  /// One-line description, in the current language.
  String get blurb => switch (this) {
        GameId.tapOrder => tr('Tap the numbers 1, 2, 3… in order.'),
        GameId.quiz => tr('Pick the right answer.'),
        GameId.pairs => tr('Flip two cards to find a pair.'),
        GameId.oddOneOut => tr('Find the one that does not belong.'),
        GameId.math => tr('Easy sums, no rush.'),
        GameId.saying => tr('Complete the well-known saying.'),
        GameId.memory => tr('Remember the words, then pick them out.'),
        GameId.opposites => tr('Find the word that means the opposite.'),
        GameId.sequence => tr('Spot the pattern.'),
        GameId.scramble => tr('Find the word in the mixed-up letters.'),
        GameId.colours => tr('Watch the colours light up, then copy them.'),
      };

  static GameId? tryParse(String? s) {
    for (final g in GameId.values) {
      if (g.name == s) return g;
    }
    return null;
  }
}

enum Difficulty {
  easy('Easy'),
  medium('Medium'),
  hard('Hard'),
  expert('Expert');

  const Difficulty(this.englishLabel);

  /// English name, for the saved daily log.
  final String englishLabel;

  /// Name shown on screen, in the current language.
  String get label => switch (this) {
        Difficulty.easy => tr('Easy'),
        Difficulty.medium => tr('Medium'),
        Difficulty.hard => tr('Hard'),
        Difficulty.expert => tr('Expert'),
      };

  Difficulty? get easier => index == 0 ? null : Difficulty.values[index - 1];
  Difficulty? get harder =>
      index == Difficulty.values.length - 1 ? null : Difficulty.values[index + 1];

  /// Hard and Expert share the "advanced" rules (letters in Tap in order,
  /// look-alike cards in Match pairs).
  bool get isAdvanced => index >= Difficulty.hard.index;

  static Difficulty? tryParse(String? s) {
    for (final d in Difficulty.values) {
      if (d.name == s) return d;
    }
    return null;
  }
}

/// One multiple-choice question (quiz, saying, odd one out, math).
class ChoiceRound {
  const ChoiceRound({
    required this.prompt,
    required this.choices,
    required this.answer,
    this.explain,
  });

  final String prompt;
  final List<String> choices;
  final String answer;

  /// Short kind sentence shown after answering.
  final String? explain;
}

/// Stars for a percentage score: 50% = 1, 80% = 2, 100% = 3.
int starsForPercent(int percent) {
  if (percent >= 100) return 3;
  if (percent >= 80) return 2;
  if (percent >= 50) return 1;
  return 0;
}

/// Match pairs has no "wrong" answers, so stars come from turns used.
/// Finishing always earns at least 1 star.
int starsForPairs({required int pairs, required int turns}) {
  if (turns <= (pairs * 1.5).ceil()) return 3;
  if (turns <= (pairs * 2.2).ceil()) return 2;
  return 1;
}

/// A 0-100 score for the daily log, from pairs and turns.
int pairsPercent({required int pairs, required int turns}) =>
    turns <= 0 ? 0 : (pairs * 100 / turns).round().clamp(0, 100);
