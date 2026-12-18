import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/speech.dart';
import '../../core/theme.dart';
import '../../core/widgets/egg_mascot.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';

/// Stars for Tap in order come from wrong taps, never from speed.
int starsForTapOrder(int mistakes) {
  if (mistakes == 0) return 3;
  if (mistakes <= 3) return 2;
  return 1;
}

/// A 0-100 score for the daily log.
int tapOrderPercent({required int tiles, required int mistakes}) =>
    (tiles * 100 / (tiles + mistakes)).round();

/// Tap in order: big jumbled tiles, tap 1, 2, 3… (Hard: 1, A, 2, B…).
///
/// Based on the trail-making test. No clock on screen and no buzzer: a
/// wrong tap turns soft orange, and after two wrong taps the right tile
/// glows as a hint.
class TapOrderGameScreen extends ConsumerStatefulWidget {
  const TapOrderGameScreen({
    super.key,
    required this.difficulty,
    required this.level,
    this.generator,
  });

  final Difficulty difficulty;
  final int level;
  final GameGenerator? generator;

  @override
  ConsumerState<TapOrderGameScreen> createState() => _TapOrderGameScreenState();
}

class _TapOrderGameScreenState extends ConsumerState<TapOrderGameScreen> {
  late final List<String> _order;
  late final List<String> _board;
  final _watch = Stopwatch();
  int _next = 0;
  int _mistakes = 0;
  int _wrongHere = 0;
  int? _flash;
  Timer? _flashTimer;

  /// Expert jumbles the tiles once, half way through.
  bool _moved = false;
  bool _done = false;
  int _stars = 0;
  GameSuggestion? _suggestion;

  late final Speech _speech;

  static const _hintAfter = 2;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechProvider.notifier);
    final gen = widget.generator ?? GameGenerator();
    _board = gen.tapBoard(widget.difficulty, widget.level);
    _order = GameGenerator.tapOrder(widget.difficulty, _board.length);
    _watch.start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _say(tr('Tap {tile}', {'tile': _order.first}));
    });
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _speech.stop();
    super.dispose();
  }

  void _say(String s) => _speech.say(s);

  bool _isDone(String label) => _order.indexOf(label) < _next;

  void _tap(int index) {
    if (_done) return;
    final label = _board[index];
    if (_isDone(label)) return;
    if (label == _order[_next]) {
      setState(() {
        _next++;
        _wrongHere = 0;
        _flash = null;
      });
      if (_next == _order.length) {
        _finish();
      } else if (widget.difficulty == Difficulty.expert &&
          !_moved &&
          _next == _order.length ~/ 2) {
        setState(() {
          _moved = true;
          _board.shuffle();
        });
        _say(tr('The tiles moved! Now find {tile}.', {'tile': _order[_next]}));
      } else {
        _say(_order[_next]);
      }
      return;
    }
    _flashTimer?.cancel();
    setState(() {
      _mistakes++;
      _wrongHere++;
      _flash = index;
    });
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _flash = null);
    });
    _say(_wrongHere >= _hintAfter
        ? tr('Look for {tile}. It is glowing.', {'tile': _order[_next]})
        : tr('Not that one. Look for {tile}.', {'tile': _order[_next]}));
  }

  Future<void> _finish() async {
    _watch.stop();
    final stars = starsForTapOrder(_mistakes);
    setState(() {
      _done = true;
      _stars = stars;
    });
    final s = await finishLevel(ref,
        game: GameId.tapOrder,
        difficulty: widget.difficulty,
        level: widget.level,
        stars: stars,
        score: tapOrderPercent(tiles: _order.length, mistakes: _mistakes));
    if (mounted) setState(() => _suggestion = s);
  }

  String get _time {
    final t = _watch.elapsed;
    final m = t.inMinutes;
    final s = t.inSeconds % 60;
    return m == 0 ? tr('{s} s', {'s': s}) : tr('{m} min {s} s', {'m': m, 's': s});
  }

  @override
  Widget build(BuildContext context) {
    const game = GameId.tapOrder;
    if (_done) {
      return GameScaffold(
        game: game,
        difficulty: widget.difficulty,
        level: widget.level,
        subtitle: tr('All done!'),
        mood: EggMood.happy,
        children: [
          GameResultView(
            game: game,
            difficulty: widget.difficulty,
            level: widget.level,
            stars: _stars,
            summary: '${switch (_mistakes) {
              0 => tr('All {n} found · no wrong taps', {'n': _order.length}),
              1 => tr('All {n} found · 1 wrong tap', {'n': _order.length}),
              _ => tr('All {n} found · {m} wrong taps', {'n': _order.length, 'm': _mistakes}),
            }}\n${tr('Took {time}', {'time': _time})}',
            suggestion: _suggestion,
          ),
        ],
      );
    }

    final theme = Theme.of(context);
    final c = game.color;
    final dark = theme.brightness == Brightness.dark;
    final target = _order[_next];
    final cols = GameGenerator.tileColumns(_board.length);
    final hard = widget.difficulty.isAdvanced;
    final message = _flash != null || _wrongHere > 0
        ? (_wrongHere >= _hintAfter
            ? tr('Look for {tile} (it is glowing)', {'tile': target})
            : tr('Not that one. Look for {tile}', {'tile': target}))
        : _next == 0
            ? tr('Find the first one')
            : tr('{n} of {total} done · Nice and steady!', {'n': _next, 'total': _order.length});

    return GameScaffold(
      game: game,
      difficulty: widget.difficulty,
      level: widget.level,
      subtitle: widget.difficulty == Difficulty.expert
          ? (_moved
                ? tr('The tiles moved! Keep going.')
                : tr('1, A, 2, B… tiles move half way!'))
          : hard
          ? tr('Number, letter: 1, A, 2, B, 3…')
          : tr('Tap 1, 2, 3… in order'),
      mood: _wrongHere > 0 ? EggMood.surprised : EggMood.happy,
      children: [
        Semantics(
          liveRegion: true,
          label: tr('Tap {tile}', {'tile': target}),
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: c.withValues(alpha: dark ? 0.28 : 0.13),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Text(_next == 0 ? tr('Start with') : tr('Tap'),
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(width: 12),
                Container(
                  key: const Key('tap-target'),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(target,
                      style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          color: dark ? const Color(0xFF4DD0E1) : c)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: cols,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: cols == 2 ? 1.5 : 1,
          children: [
            for (final (i, label) in _board.indexed)
              _Tile(
                label: label,
                fontSize: switch (cols) { 2 => 48, 3 => 42, _ => 32 },
                done: _isDone(label),
                wrong: _flash == i,
                hint: _wrongHere >= _hintAfter && label == target,
                letter: label.codeUnitAt(0) >= 65,
                onTap: () => _tap(i),
              ),
          ],
        ),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: _next / _order.length,
            minHeight: 12,
            color: c,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
        ),
        const SizedBox(height: 10),
        Text(message,
            key: const Key('tap-message'),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.fontSize,
    required this.done,
    required this.wrong,
    required this.hint,
    required this.letter,
    required this.onTap,
  });

  final String label;
  final double fontSize;
  final bool done;
  final bool wrong;
  final bool hint;
  final bool letter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final Color fill;
    final Color border;
    Color text = letter
        ? (dark ? const Color(0xFFB39DDB) : const Color(0xFF5E35B1))
        : scheme.onSurface;
    if (done) {
      fill = EggColors.leaf;
      border = EggColors.leaf;
      text = Colors.white;
    } else if (wrong) {
      fill = EggColors.coral.withValues(alpha: dark ? 0.3 : 0.16);
      border = EggColors.coral;
    } else if (hint) {
      fill = scheme.surfaceContainerLowest;
      border = EggColors.yolk;
    } else {
      fill = scheme.surfaceContainerLowest;
      border = scheme.outlineVariant;
    }
    return Semantics(
      button: true,
      label: done ? tr('{tile}, done', {'tile': label}) : label,
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('tile-$label'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border, width: hint ? 4 : 2),
            boxShadow: hint
                ? [
                    BoxShadow(
                        color: EggColors.yolk.withValues(alpha: 0.45),
                        blurRadius: 14,
                        spreadRadius: 2),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(label,
              style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w800,
                  color: text,
                  height: 1)),
        ),
      ),
    );
  }
}
