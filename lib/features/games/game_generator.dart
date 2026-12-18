import 'dart:math';

import '../../core/i18n.dart';
import 'game_content.dart';
import 'game_models.dart';

/// Builds the rounds for one level. Pure Dart so it is easy to test.
///
/// Difficulty sets the kind of content; the level (1-5) adds a little more
/// each step: more questions, more pairs, bigger numbers.
class GameGenerator {
  GameGenerator({Random? random}) : _r = random ?? Random();
  final Random _r;

  /// Number of questions in a multiple-choice level: 6 to 10, Expert 8 to 12.
  static int roundsFor(Difficulty d, int level) =>
      5 +
      level.clamp(1, levelsPerDifficulty) +
      (d == Difficulty.expert ? 2 : 0);

  /// Number of answer buttons: 3 on Easy, 4 on Medium and Hard, 5 on Expert.
  static int choicesFor(Difficulty d) => switch (d) {
    Difficulty.easy => 3,
    Difficulty.medium || Difficulty.hard => 4,
    Difficulty.expert => 5,
  };

  static int _pick(Map<Difficulty, List<int>> table, Difficulty d, int level) =>
      table[d]![level.clamp(1, levelsPerDifficulty) - 1];

  static int pairsFor(Difficulty d, int level) => _pick(
    const {
      Difficulty.easy: [4, 4, 5, 5, 6],
      Difficulty.medium: [6, 7, 7, 8, 8],
      Difficulty.hard: [8, 9, 9, 10, 10],
      Difficulty.expert: [10, 11, 11, 12, 12],
    },
    d,
    level,
  );

  static int memoryWordsFor(Difficulty d, int level) => _pick(
    const {
      Difficulty.easy: [3, 4, 4, 4, 5],
      Difficulty.medium: [5, 6, 6, 6, 7],
      Difficulty.hard: [7, 7, 8, 8, 8],
      Difficulty.expert: [9, 10, 11, 11, 12],
    },
    d,
    level,
  );

  List<ChoiceRound> choiceRounds(GameId game, Difficulty d, int level) {
    final n = roundsFor(d, level);
    return switch (game) {
      GameId.quiz => _fromBank(GameContent.quiz[d]!, d, n, 'quiz'),
      GameId.saying => _fromBank(GameContent.sayings[d]!, d, n, 'saying'),
      GameId.oddOneOut => _unique(n, () => _oddOneOut(d), key: (r) => r.answer),
      GameId.math => _math(d, level, n),
      GameId.opposites => _fromBank(GameContent.opposites[d]!, d, n, 'opposite'),
      GameId.sequence => _unique(n, () => _sequence(d, level.clamp(1, levelsPerDifficulty))),
      GameId.scramble => _scramble(d, n),
      GameId.pairs || GameId.memory || GameId.colours || GameId.tapOrder =>
        throw ArgumentError('${game.name} is not a multiple-choice game'),
    };
  }

  // ------------------------------------------------------------ bank games

  List<ChoiceRound> _fromBank(List<QuizItem> bank, Difficulty d, int n, String kind) {
    final picked = (List.of(bank)..shuffle(_r)).take(n);
    final wrongCount = choicesFor(d) - 1;
    return [
      for (final q in picked)
        ChoiceRound(
          prompt: switch (kind) {
            // Non-breaking space keeps "…" on the same line as the last word.
            'saying' => tr('Finish the saying:\n"{saying}"',
                {'saying': q.question.replaceAll(' …', ' …')}),
            'opposite' => tr('What is the opposite of\n"{word}"?',
                {'word': q.question.toUpperCase()}),
            _ => q.question,
          },
          choices: [q.answer, ...q.wrong.take(wrongCount)]..shuffle(_r),
          answer: q.answer,
          explain: switch (kind) {
            // English sayings have a space before the missing end; Thai
            // and Chinese do not.
            'saying' => tr('"{saying}."', {
                'saying': '${q.question.replaceAll(' …', '').replaceAll('…', '')}'
                    '${appLanguage == AppLanguage.en ? ' ' : ''}${q.answer}'
              }),
            'opposite' => tr('The opposite of {word} is {answer}.',
                {'word': q.question, 'answer': q.answer}),
            _ => q.fact,
          },
        ),
    ];
  }

  // ----------------------------------------------------------- odd one out

  ChoiceRound _oddOneOut(Difficulty d) {
    final keys = GameContent.groups.keys.toList();
    late String mainKey, oddKey;
    final close = switch (d) {
      Difficulty.easy => false,
      Difficulty.medium => _r.nextBool(),
      Difficulty.hard || Difficulty.expert => true,
    };
    if (close) {
      final pair = List.of(
        GameContent.closeGroups[_r.nextInt(GameContent.closeGroups.length)],
      )..shuffle(_r);
      mainKey = pair[0];
      oddKey = pair[1];
    } else {
      mainKey = keys[_r.nextInt(keys.length)];
      do {
        oddKey = keys[_r.nextInt(keys.length)];
      } while (oddKey == mainKey);
    }
    final main = GameContent.groups[mainKey]!;
    final odd = GameContent.groups[oddKey]!;
    final sameCount = choicesFor(d) - 1;
    final same = (List.of(main.items)..shuffle(_r)).take(sameCount).toList();
    final oddWord = odd.items[_r.nextInt(odd.items.length)];
    return ChoiceRound(
      prompt: tr('Which one does not belong?'),
      choices: [...same, oddWord]..shuffle(_r),
      answer: oddWord,
      explain: tr('{word} is {one}. The others are {many}.',
          {'word': oddWord, 'one': odd.one, 'many': main.many}),
    );
  }

  // ------------------------------------------------------------------ math

  List<ChoiceRound> _math(Difficulty d, int level, int n) {
    final lv = level.clamp(1, levelsPerDifficulty);
    return _unique(n, () => _mathRound(d, lv));
  }

  /// [n] rounds from [make] with no repeated question.
  /// [key] decides what counts as the same question (default: the prompt).
  List<ChoiceRound> _unique(int n, ChoiceRound Function() make,
      {String Function(ChoiceRound)? key}) {
    final rounds = <ChoiceRound>[];
    final seen = <String>{};
    var guard = 0;
    while (rounds.length < n && guard++ < 1000) {
      final r = make();
      if (seen.add(key?.call(r) ?? r.prompt)) rounds.add(r);
    }
    return rounds;
  }

  ChoiceRound _mathRound(Difficulty d, int lv) {
    switch (d) {
      case Difficulty.easy:
        final max = const [8, 10, 10, 12, 15][lv - 1];
        final minus = lv >= 2 && _r.nextBool();
        return minus ? _sub(max, d) : _add(max, d);
      case Difficulty.medium:
        final max = const [30, 40, 50, 60, 80][lv - 1];
        final pick = _r.nextInt(lv >= 2 ? 3 : 2);
        if (pick == 2) return _times(const [2, 3, 4, 5, 10], 10, d);
        return pick == 0 ? _add(max, d) : _sub(max, d);
      case Difficulty.hard:
        final kinds = lv == 1 ? 3 : (lv == 2 ? 4 : 5);
        return switch (_r.nextInt(kinds)) {
          0 => _add(200, d),
          1 => _sub(200, d),
          2 => _times(const [3, 4, 6, 7, 8, 9, 11, 12], 12, d),
          3 => _change(d),
          _ => _divide(const [2, 3, 4, 5, 6, 7, 8, 9], d),
        };
      case Difficulty.expert:
        final kinds = lv <= 2 ? 3 : 4;
        return switch (_r.nextInt(kinds)) {
          0 => _twoStep(d),
          1 => _divide(const [6, 7, 8, 9, 11, 12], d),
          2 => _bigChange(d),
          _ => _times(const [11, 12, 13, 15, 25], 9, d),
        };
    }
  }

  /// a + b with the answer no bigger than [max].
  ChoiceRound _add(int max, Difficulty d) {
    final a = 1 + _r.nextInt(max - 1);
    final b = 1 + _r.nextInt(max - a);
    return _numberRound('$a + $b = ?', a + b, d, spread: max >= 30 ? 10 : 2);
  }

  /// a - b with a no bigger than [max] and a non-negative answer.
  ChoiceRound _sub(int max, Difficulty d) {
    final a = 2 + _r.nextInt(max - 1);
    final b = 1 + _r.nextInt(a - 1);
    return _numberRound('$a − $b = ?', a - b, d, spread: max >= 30 ? 10 : 2);
  }

  ChoiceRound _times(List<int> tables, int upTo, Difficulty d) {
    final a = tables[_r.nextInt(tables.length)];
    final b = 1 + _r.nextInt(upTo);
    return _numberRound('$a × $b = ?', a * b, d, spread: a);
  }

  /// a ÷ b with a whole-number answer.
  ChoiceRound _divide(List<int> by, Difficulty d) {
    final b = by[_r.nextInt(by.length)];
    final answer = 2 + _r.nextInt(11);
    return _numberRound('${answer * b} ÷ $b = ?', answer, d, spread: 2);
  }

  /// a + b − c, or a × b + c.
  ChoiceRound _twoStep(Difficulty d) {
    if (_r.nextBool()) {
      final a = 10 + _r.nextInt(60);
      final b = 5 + _r.nextInt(40);
      final c = 2 + _r.nextInt(a + b - 2);
      return _numberRound('$a + $b − $c = ?', a + b - c, d, spread: 10);
    }
    final a = 2 + _r.nextInt(8);
    final b = 2 + _r.nextInt(8);
    final c = 1 + _r.nextInt(20);
    return _numberRound('$a × $b + $c = ?', a * b + c, d, spread: a);
  }

  /// Two items paid with a 500 baht note.
  ChoiceRound _bigChange(Difficulty d) {
    final one = 5 * (4 + _r.nextInt(30)); // 20 .. 165
    final two = 5 * (4 + _r.nextInt(30));
    return _numberRound(
      tr('You buy rice for {one} baht and fruit for {two} baht.\n'
          'You pay with a 500 baht note.\nHow much change do you get?',
          {'one': one, 'two': two}),
      500 - one - two,
      d,
      spread: 10,
      unit: tr(' baht'),
    );
  }

  /// Paying with a 100 baht note.
  ChoiceRound _change(Difficulty d) {
    final cost = 5 * (1 + _r.nextInt(19)); // 5 .. 95
    return _numberRound(
      tr('You pay with a 100 baht note.\nThe item costs {cost} baht.\nHow much change do you get?',
          {'cost': cost}),
      100 - cost,
      d,
      spread: 10,
      unit: tr(' baht'),
    );
  }

  /// Wrong answers are close to the right one so guessing is not obvious.
  ChoiceRound _numberRound(String prompt, int answer, Difficulty d,
      {required int spread, String unit = ''}) {
    final need = choicesFor(d) - 1;
    final offsets = <int>{1, -1, 2, -2, spread, -spread, spread + 1, -(spread + 1), 3, -3};
    final wrong = <int>{};
    final pool = offsets.toList()..shuffle(_r);
    for (final o in pool) {
      final v = answer + o;
      if (v >= 0 && v != answer) wrong.add(v);
      if (wrong.length == need) break;
    }
    var extra = 4;
    while (wrong.length < need) {
      if (answer + extra != answer) wrong.add(answer + extra);
      extra++;
    }
    final choices = [answer, ...wrong].map((v) => '$v$unit').toList()..shuffle(_r);
    return ChoiceRound(
      prompt: prompt,
      choices: choices,
      answer: '$answer$unit',
      explain: tr('The answer is {answer}.', {'answer': '$answer$unit'}),
    );
  }

  // ------------------------------------------------------ what comes next

  ChoiceRound _sequence(Difficulty d, int lv) {
    // Which pattern kinds each difficulty uses; higher levels add more.
    final kinds = switch (d) {
      Difficulty.easy => [
        'up1',
        'up2',
        'day',
        if (lv >= 2) 'down1',
        if (lv >= 3) 'up10',
      ],
      Difficulty.medium => [
        'up3',
        'up5',
        'month',
        'double',
        if (lv >= 2) 'down2',
        if (lv >= 3) 'skipday',
      ],
      Difficulty.hard => [
        'grow',
        'triple',
        'alternate',
        'monthback',
        if (lv >= 2) 'down7',
        if (lv >= 3) 'squares',
      ],
      Difficulty.expert => [
        'fib',
        'addDouble',
        'squares',
        'down9',
        if (lv >= 2) 'skipmonth',
        if (lv >= 3) 'cubes',
      ],
    };
    final kind = kinds[_r.nextInt(kinds.length)];
    const shown = 4;

    ChoiceRound numbers(List<int> seq, int spread) => _numberRound(
          tr('What comes next?\n{seq},  ?', {'seq': seq.take(shown).join(',  ')}),
          seq[shown],
          d,
          spread: spread,
        );

    List<int> step(int start, int by) => [for (var i = 0; i <= shown; i++) start + by * i];

    switch (kind) {
      case 'up1':
        return numbers(step(1 + _r.nextInt(10), 1), 2);
      case 'up2':
        return numbers(step(2 * _r.nextInt(6), 2), 2);
      case 'down1':
        return numbers(step(6 + _r.nextInt(10), -1), 2);
      case 'up10':
        return numbers(step(10 * (1 + _r.nextInt(4)), 10), 10);
      case 'up3':
        return numbers(step(_r.nextInt(10), 3), 3);
      case 'up5':
        return numbers(step(5 * _r.nextInt(6), 5), 5);
      case 'down2':
        return numbers(step(12 + _r.nextInt(20), -2), 2);
      case 'double':
        final a = 1 + _r.nextInt(3);
        return numbers([for (var i = 0; i <= shown; i++) a * (1 << i)], 4);
      case 'triple':
        final a = 1 + _r.nextInt(2);
        return numbers([for (var i = 0; i <= shown; i++) a * _pow(3, i)], 10);
      case 'grow':
        // +1, +2, +3, +4 ...
        var v = 1 + _r.nextInt(5);
        final seq = <int>[];
        for (var i = 0; i <= shown; i++) {
          seq.add(v);
          v += i + 1;
        }
        return numbers(seq, 2);
      case 'alternate':
        // +3, -1, +3, -1 ...
        var v = 2 + _r.nextInt(8);
        final seq = <int>[];
        for (var i = 0; i <= shown; i++) {
          seq.add(v);
          v += i.isEven ? 3 : -1;
        }
        return numbers(seq, 2);
      case 'down7':
        return numbers(step(40 + _r.nextInt(30), -7), 7);
      case 'squares':
        final a = 1 + _r.nextInt(4);
        return numbers([for (var i = 0; i <= shown; i++) (a + i) * (a + i)], 3);
      case 'fib':
        // Each number is the two before it added together.
        var a = 1 + _r.nextInt(3), b = a + 1 + _r.nextInt(3);
        final seq = <int>[];
        for (var i = 0; i <= shown; i++) {
          seq.add(a);
          (a, b) = (b, a + b);
        }
        return numbers(seq, 3);
      case 'addDouble':
        // +2, ×2, +2, ×2 ...
        var v = 1 + _r.nextInt(4);
        final seq = <int>[];
        for (var i = 0; i <= shown; i++) {
          seq.add(v);
          v = i.isEven ? v + 2 : v * 2;
        }
        return numbers(seq, 4);
      case 'down9':
        return numbers(step(60 + _r.nextInt(40), -9), 9);
      case 'cubes':
        final a = 1 + _r.nextInt(2);
        return numbers([
          for (var i = 0; i <= shown; i++) (a + i) * (a + i) * (a + i),
        ], 10);
      case 'skipmonth':
        return _names(GameContent.months, -2, _r.nextInt(12), d, 'month');
      case 'day':
        return _names(GameContent.weekdays, 1, 1 + _r.nextInt(4), d, 'day');
      case 'skipday':
        return _names(GameContent.weekdays, 2, 0, d, 'day');
      case 'month':
        return _names(GameContent.months, 1, _r.nextInt(12), d, 'month');
      case 'monthback':
        return _names(GameContent.months, -1, _r.nextInt(12), d, 'month');
    }
    throw StateError('unknown sequence $kind');
  }

  static int _pow(int b, int e) {
    var v = 1;
    for (var i = 0; i < e; i++) {
      v *= b;
    }
    return v;
  }

  /// Days or months stepping by [by] (can be negative), wrapping around.
  ChoiceRound _names(List<String> names, int by, int start, Difficulty d, String what) {
    final len = names.length;
    const shownCount = 3;
    final seq = [for (var i = 0; i <= shownCount; i++) names[(start + by * i) % len]];
    final answer = seq.last;
    final wrong = (List.of(names)..remove(answer)..removeWhere(seq.contains)..shuffle(_r))
        .take(choicesFor(d) - 1);
    return ChoiceRound(
      prompt: what == 'day'
          ? tr('Which day comes next?\n{seq},  ?', {'seq': seq.take(shownCount).join(',  ')})
          : tr('Which month comes next?\n{seq},  ?', {'seq': seq.take(shownCount).join(',  ')}),
      choices: [answer, ...wrong]..shuffle(_r),
      answer: answer,
      explain: tr('After {last} comes {answer}.', {'last': seq[shownCount - 1], 'answer': answer}),
    );
  }

  // --------------------------------------------------------- word scramble

  List<ChoiceRound> _scramble(Difficulty d, int n) {
    final pool = List.of(GameContent.scrambleWords[d]!)..shuffle(_r);
    return [
      for (final word in pool.take(n))
        ChoiceRound(
          prompt: tr('Which word is hidden here?\n{tiles}', {'tiles': scrambled(word).join(' ')}),
          choices: [word, ...scrambleDistractors(word, d)]..shuffle(_r),
          answer: word,
          explain: tr('The letters spell {word}.', {'word': word}),
        ),
    ];
  }

  /// Wrong choices for Word scramble. From Medium up they look alike: the
  /// closest length first, then the same first letter, so counting letters
  /// is not enough.
  List<String> scrambleDistractors(String word, Difficulty d) {
    final need = choicesFor(d) - 1;
    final all =
        {for (final l in GameContent.scrambleWords.values) ...l}.toList()
          ..remove(word)
          ..shuffle(_r);
    if (d == Difficulty.easy) {
      final same =
          GameContent.scrambleWords[d]!.where((w) => w != word).toList()
            ..shuffle(_r);
      return same.take(need).toList();
    }
    final tiles = letterUnits(word);
    int score(String w) {
      final t = letterUnits(w);
      return (t.length - tiles.length).abs() * 2 + (t.first == tiles.first ? 0 : 1);
    }
    all.sort((a, b) => score(a).compareTo(score(b)));
    return all.take(need).toList();
  }

  /// Words for one level of Word scramble, typing version.
  List<String> scrambleWords(Difficulty d, int level) => (List.of(
    GameContent.scrambleWords[d]!,
  )..shuffle(_r)).take(roundsFor(d, level)).toList();

  /// The tiles of [word] (see [letterUnits]) jumbled, never in the right
  /// order.
  List<String> scrambled(String word) {
    final tiles = letterUnits(word);
    for (var i = 0; i < 20; i++) {
      final m = List.of(tiles)..shuffle(_r);
      if (m.join() != word) return m;
    }
    return tiles.reversed.toList();
  }

  // ------------------------------------------------------ colour sequence

  /// Colours to copy in one round of Colour sequence.
  static int coloursFor(Difficulty d, int level) => _pick(
    const {
      Difficulty.easy: [3, 3, 4, 4, 5],
      Difficulty.medium: [4, 5, 5, 6, 6],
      Difficulty.hard: [6, 6, 7, 7, 8],
      Difficulty.expert: [8, 8, 9, 9, 10],
    },
    d,
    level,
  );

  /// Rounds per Colour sequence level (5, so 3 right = 1 star, 4 = 2, 5 = 3).
  static const colourRounds = 5;

  /// A sequence of pad numbers 0-3. Never the same pad 3 times in a row.
  List<int> colourSequence(Difficulty d, int level) {
    final n = coloursFor(d, level);
    final seq = <int>[];
    while (seq.length < n) {
      final v = _r.nextInt(4);
      final len = seq.length;
      if (len >= 2 && seq[len - 1] == v && seq[len - 2] == v) continue;
      seq.add(v);
    }
    return seq;
  }

  // ---------------------------------------------------------- tap in order

  /// Tiles on the board for one Tap in order level.
  static int tilesFor(Difficulty d, int level) => _pick(
    const {
      Difficulty.easy: [6, 9, 9, 9, 12],
      Difficulty.medium: [12, 12, 16, 16, 16],
      Difficulty.hard: [8, 10, 12, 14, 16],
      Difficulty.expert: [16, 16, 20, 20, 20],
    },
    d,
    level,
  );

  /// Tiles per row: few tiles get bigger tiles.
  static int tileColumns(int tiles) => tiles <= 6
      ? 2
      : tiles <= 12
          ? 3
          : 4;

  /// The order to tap: 1, 2, 3… or, on Hard and Expert, 1, A, 2, B, 3, C…
  static List<String> tapOrder(Difficulty d, int tiles) => [
    for (var i = 0; i < tiles; i++)
      if (!d.isAdvanced)
        '${i + 1}'
      else if (i.isEven)
        '${i ~/ 2 + 1}'
      else
        GameContent.orderLetters[i ~/ 2],
  ];

  /// The same labels, jumbled for the board.
  List<String> tapBoard(Difficulty d, int level) =>
      tapOrder(d, tilesFor(d, level))..shuffle(_r);

  // ------------------------------------------------------- pairs / memory

  /// Cards for Match pairs (each appears twice, shuffled).
  /// Hard and Expert pick look-alike cards from as few groups as possible.
  List<PairCard> pairsDeck(Difficulty d, int level) {
    final count = pairsFor(d, level);
    final groups = GameContent.pairGroups.values.toList()..shuffle(_r);
    final List<PairCard> pool;
    if (d.isAdvanced) {
      pool = [for (final g in groups.take(count <= 16 ? 2 : 3)) ...g];
    } else {
      pool = [for (final g in groups) ...g];
    }
    final picked = (pool..shuffle(_r)).take(count).toList();
    return [...picked, ...picked]..shuffle(_r);
  }

  /// Words to remember and different words to pick from.
  ({List<String> words, List<String> distractors}) memorySet(Difficulty d, int level) {
    final n = memoryWordsFor(d, level);
    final all = List.of(GameContent.memoryWords)..shuffle(_r);
    return (words: all.take(n).toList(), distractors: all.skip(n).take(n).toList());
  }
}
