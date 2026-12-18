import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/speech.dart';
import '../../core/theme.dart';
import '../../core/widgets/egg_mascot.dart';
import 'game_content.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';

/// Match pairs: flip two cards; if they match they stay open.
/// No timer, no fail: stars come from the number of turns.
class PairsGameScreen extends ConsumerStatefulWidget {
  const PairsGameScreen({
    super.key,
    required this.difficulty,
    required this.level,
    this.generator,
  });

  final Difficulty difficulty;
  final int level;
  final GameGenerator? generator;

  @override
  ConsumerState<PairsGameScreen> createState() => _PairsGameScreenState();
}

class _PairsGameScreenState extends ConsumerState<PairsGameScreen> {
  // Read once: ref cannot be used in dispose().
  late final Speech _speech;

  static const _palette = [
    EggColors.coral,
    EggColors.teal,
    EggColors.lavender,
    EggColors.leaf,
    EggColors.sky,
    EggColors.rose,
    EggColors.yolkDeep,
  ];

  late final List<PairCard> _deck;
  late final Map<String, Color> _colors;
  final _matched = <int>{};
  final _open = <int>[];
  int _turns = 0;
  bool _busy = false;
  bool _hintUsed = false;
  bool _showAll = false;
  bool _finished = false;
  int _stars = 0;
  GameSuggestion? _suggestion;
  Timer? _timer;

  int get _pairs => _deck.length ~/ 2;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechProvider.notifier);
    _deck = (widget.generator ?? GameGenerator()).pairsDeck(widget.difficulty, widget.level);
    final names = _deck.map((c) => c.name).toSet().toList();
    // Hard and Expert: every card the same colour, so you must look at the picture.
    _colors = {
      for (var i = 0; i < names.length; i++)
        names[i]: widget.difficulty.isAdvanced
            ? EggColors.teal
            : _palette[i % _palette.length],
    };
    WidgetsBinding.instance.addPostFrameCallback((_) => ref
        .read(speechProvider.notifier)
        .say(tr('Find the {n} pairs. Tap two cards to turn them over.', {'n': _pairs})));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _speech.stop();
    super.dispose();
  }

  void _tap(int i) {
    if (_busy || _showAll || _matched.contains(i) || _open.contains(i)) return;
    setState(() => _open.add(i));
    ref.read(speechProvider.notifier).say(_deck[i].name);
    if (_open.length < 2) return;

    _turns++;
    final a = _open[0], b = _open[1];
    if (_deck[a].name == _deck[b].name) {
      setState(() {
        _matched.addAll([a, b]);
        _open.clear();
      });
      if (_matched.length == _deck.length) _finish();
      return;
    }
    // Not a pair: leave them open a moment so they can be remembered.
    _busy = true;
    _timer = Timer(const Duration(milliseconds: 1400), () {
      if (!mounted) return;
      setState(() {
        _open.clear();
        _busy = false;
      });
    });
  }

  void _hint() {
    if (_hintUsed || _busy) return;
    setState(() {
      _hintUsed = true;
      _showAll = true;
    });
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showAll = false);
    });
  }

  Future<void> _finish() async {
    final stars = starsForPairs(pairs: _pairs, turns: _turns);
    setState(() {
      _finished = true;
      _stars = stars;
    });
    final s = await finishLevel(ref,
        game: GameId.pairs,
        difficulty: widget.difficulty,
        level: widget.level,
        stars: stars,
        score: pairsPercent(pairs: _pairs, turns: _turns));
    if (mounted) setState(() => _suggestion = s);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_finished) {
      return GameScaffold(
        game: GameId.pairs,
        difficulty: widget.difficulty,
        level: widget.level,
        subtitle: tr('All pairs found!'),
        children: [
          GameResultView(
            game: GameId.pairs,
            difficulty: widget.difficulty,
            level: widget.level,
            stars: _stars,
            summary: _turns == 1
                ? tr('{n} pairs in 1 turn', {'n': _pairs})
                : tr('{n} pairs in {turns} turns', {'n': _pairs, 'turns': _turns}),
            suggestion: _suggestion,
          ),
        ],
      );
    }

    final cols = _deck.length <= 12 ? 3 : 4;
    return GameScaffold(
      game: GameId.pairs,
      difficulty: widget.difficulty,
      level: widget.level,
      subtitle: tr('Find {n} pairs', {'n': _pairs}),
      mood: _busy ? EggMood.surprised : EggMood.happy,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(tr('Pairs {n} of {total}', {'n': _matched.length ~/ 2, 'total': _pairs}),
                  style: theme.textTheme.titleLarge),
            ),
            Text(tr('Turns {n}', {'n': _turns}), style: theme.textTheme.titleLarge),
          ],
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: cols,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.82,
          children: [
            for (var i = 0; i < _deck.length; i++)
              _Card(
                card: _deck[i],
                color: _colors[_deck[i].name]!,
                faceUp: _showAll || _matched.contains(i) || _open.contains(i),
                matched: _matched.contains(i),
                onTap: () => _tap(i),
              ),
          ],
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: _hintUsed ? null : _hint,
          icon: const Icon(Icons.visibility_rounded),
          label: Text(_hintUsed ? tr('Hint used') : tr('Hint: show all for 3 seconds')),
        ),
        const SizedBox(height: 8),
        Text(tr('Cards that do not match stay open for a moment, so you can remember them.'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.card,
    required this.color,
    required this.faceUp,
    required this.matched,
    required this.onTap,
  });

  final PairCard card;
  final Color color;
  final bool faceUp;
  final bool matched;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      label: faceUp ? card.name : tr('Hidden card'),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: faceUp ? scheme.surface : null,
            gradient: faceUp
                ? null
                : const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [EggColors.teal, EggColors.sky],
                  ),
            border: Border.all(
              color: matched ? Colors.green : (faceUp ? color : Colors.transparent),
              width: 3,
            ),
          ),
          child: faceUp
              ? Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(card.icon, size: 40, color: color),
                      const SizedBox(height: 4),
                      FittedBox(
                        child: Text(card.name,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface)),
                      ),
                    ],
                  ),
                )
              : const Center(
                  child: Icon(Icons.egg_rounded, color: Colors.white70, size: 34),
                ),
        ),
      ),
    );
  }
}
