import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import 'game_content_en.dart';
import 'game_content_th.dart';
import 'game_content_zh.dart';
import 'game_models.dart';

/// Built-in content for the brain games. Everything works offline.
/// Written for older adults: everyday words, no trick questions.

class QuizItem {
  const QuizItem(this.question, this.answer, this.wrong, [this.fact]);
  final String question;
  final String answer;

  /// At least 3 wrong answers (4 on Expert). Easy uses the first 2.
  final List<String> wrong;
  final String? fact;
}

/// Everything the games need in one language.
class ContentBank {
  const ContentBank({
    required this.quiz,
    required this.sayings,
    required this.opposites,
    required this.scrambleWords,
    required this.weekdays,
    required this.months,
    required this.groups,
    required this.closeGroups,
    required this.memoryWords,
    required this.pairGroups,
    required this.orderLetters,
  });

  /// General knowledge, by difficulty.
  final Map<Difficulty, List<QuizItem>> quiz;

  /// Finish the saying: question is the start, answer the missing end.
  final Map<Difficulty, List<QuizItem>> sayings;

  /// Opposites: question is the word, answer its opposite.
  final Map<Difficulty, List<QuizItem>> opposites;

  /// Words for Word scramble (longer = harder). Split into tiles with
  /// [letterUnits].
  final Map<Difficulty, List<String>> scrambleWords;
  final List<String> weekdays;
  final List<String> months;

  /// Odd one out groups. Every word belongs to exactly one group.
  final Map<String, OddGroup> groups;

  /// Group pairs that are easy to mix up (Hard and Expert, sometimes Medium).
  final List<List<String>> closeGroups;

  /// Words for Memory words: concrete, easy to picture, all different.
  final List<String> memoryWords;

  /// Cards for Match pairs, grouped so Hard can use look-alike sets.
  final Map<String, List<PairCard>> pairGroups;

  /// The 10 letters for Tap in order on Hard and Expert (1, A, 2, B…).
  final List<String> orderLetters;
}

/// The game content in the language in use.
class GameContent {
  static ContentBank get current => of(appLanguage);

  static ContentBank of(AppLanguage lang) => switch (lang) {
        AppLanguage.en => contentEn,
        AppLanguage.th => contentTh,
        AppLanguage.zh => contentZh,
      };

  static Map<Difficulty, List<QuizItem>> get quiz => current.quiz;
  static Map<Difficulty, List<QuizItem>> get sayings => current.sayings;
  static Map<Difficulty, List<QuizItem>> get opposites => current.opposites;
  static Map<Difficulty, List<String>> get scrambleWords => current.scrambleWords;
  static List<String> get weekdays => current.weekdays;
  static List<String> get months => current.months;
  static Map<String, OddGroup> get groups => current.groups;
  static List<List<String>> get closeGroups => current.closeGroups;
  static List<String> get memoryWords => current.memoryWords;
  static Map<String, List<PairCard>> get pairGroups => current.pairGroups;
  static List<String> get orderLetters => current.orderLetters;
}

/// Splits a word into the tiles shown in Word scramble: letters in
/// English, characters in Chinese, and in Thai a letter together with the
/// vowel and tone marks written above or below it (so "ต่" is one tile).
List<String> letterUnits(String word) {
  final out = <String>[];
  for (final r in word.runes) {
    final ch = String.fromCharCode(r);
    if (out.isNotEmpty && _thaiMark(r)) {
      out[out.length - 1] += ch;
    } else {
      out.add(ch);
    }
  }
  return out;
}

bool _thaiMark(int r) =>
    r == 0x0E31 || (r >= 0x0E34 && r <= 0x0E3A) || (r >= 0x0E47 && r <= 0x0E4E);

class OddGroup {
  const OddGroup(this.one, this.many, this.items);

  /// "a fruit" — used in "Carrot is not a fruit."
  final String one;

  /// "fruits" — used in "The others are fruits."
  final String many;
  final List<String> items;
}

class PairCard {
  const PairCard(this.name, this.icon);
  final String name;
  final IconData icon;
}
