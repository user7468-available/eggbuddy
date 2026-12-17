import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/speech.dart';
import '../../core/widgets/egg_mascot.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';

enum _Step { ready, watch, copy, feedback, result }

/// Colour sequence: four big coloured pads light up in order, then the
/// player taps them in the same order. 5 rounds per level.
class ColoursGameScreen extends ConsumerStatefulWidget {
  const ColoursGameScreen({
    super.key,
    required this.difficulty,
    required this.level,
    this.generator,
  });

  final Difficulty difficulty;
  final int level;
  final GameGenerator? generator;

  @override
  ConsumerState<ColoursGameScreen> createState() => _ColoursGameScreenState();
}

class _ColoursGameScreenState extends ConsumerState<ColoursGameScreen> {
  static const _pads = [
    (name: 'Red', color: Color(0xFFE53935)),
    (name: 'Blue', color: Color(0xFF1E88E5)),
    (name: 'Green', color: Color(0xFF43A047)),
    (name: 'Yellow', color: Color(0xFFFDD835)),
  ];

  late final GameGenerator _gen;
  List<int> _seq = const [];
  int _round = 0;
  int _correct = 0;
  int _tapped = 0;
  int? _lit;
  bool _lastRight = false;
  _Step _step = _Step.ready;
  int _stars = 0;
  GameSuggestion? _suggestion;
  Timer? _timer;

  /// Slower on Easy so it is easy to follow.
  Duration get _beat => switch (widget.difficulty) {
    Difficulty.easy => const Duration(milliseconds: 950),
    Difficulty.medium => const Duration(milliseconds: 800),
    Difficulty.hard => const Duration(milliseconds: 650),
    Difficulty.expert => const Duration(milliseconds: 550),
  };

  @override
  void initState() {
    super.initState();
    _gen = widget.generator ?? GameGenerator();
  }

  @override
  void dispose() {
    _timer?.cancel();
    ref.read(speechProvider.notifier).stop();
    super.dispose();
  }

  void _startRound() {
    _timer?.cancel();
    setState(() {
      _seq = _gen.colourSequence(widget.difficulty, widget.level);
      _tapped = 0;
      _lit = null;
      _step = _Step.watch;
    });
    _play(0);
  }

  /// Lights pad [i] of the sequence, then a short gap, then the next one.
  void _play(int i) {
    if (!mounted) return;
    if (i >= _seq.length) {
      setState(() {
        _lit = null;
        _step = _Step.copy;
      });
      ref.read(speechProvider.notifier).say('Your turn.');
      return;
    }
    setState(() => _lit = _seq[i]);
    ref.read(speechProvider.notifier).say(_pads[_seq[i]].name);
    _timer = Timer(_beat, () {
      if (!mounted) return;
      setState(() => _lit = null);
      _timer = Timer(const Duration(milliseconds: 300), () => _play(i + 1));
    });
  }

  void _tap(int pad) {
    if (_step != _Step.copy) return;
    _flash(pad);
    if (pad != _seq[_tapped]) {
      _endRound(false);
      return;
    }
    _tapped++;
    if (_tapped == _seq.length) _endRound(true);
  }

  void _flash(int pad) {
    _timer?.cancel();
    setState(() => _lit = pad);
    _timer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _lit = null);
    });
  }

  void _endRound(bool right) {
    setState(() {
      if (right) _correct++;
      _lastRight = right;
      _step = _Step.feedback;
    });
    ref.read(speechProvider.notifier).say(right ? 'Correct!' : 'Not quite.');
  }

  Future<void> _next() async {
    if (_round + 1 < GameGenerator.colourRounds) {
      setState(() => _round++);
      _startRound();
      return;
    }
    final percent = (_correct * 100 / GameGenerator.colourRounds).round();
    final stars = starsForPercent(percent);
    setState(() {
      _stars = stars;
      _step = _Step.result;
    });
    final s = await finishLevel(ref,
        game: GameId.colours,
        difficulty: widget.difficulty,
        level: widget.level,
        stars: stars,
        score: percent);
    if (mounted) setState(() => _suggestion = s);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = GameId.colours.color;
    const total = GameGenerator.colourRounds;

    if (_step == _Step.result) {
      return GameScaffold(
        game: GameId.colours,
        difficulty: widget.difficulty,
        level: widget.level,
        subtitle: 'All done!',
        mood: _stars >= 1 ? EggMood.happy : EggMood.neutral,
        children: [
          GameResultView(
            game: GameId.colours,
            difficulty: widget.difficulty,
            level: widget.level,
            stars: _stars,
            summary: '$_correct of $total rounds right',
            suggestion: _suggestion,
          ),
        ],
      );
    }

    final length = GameGenerator.coloursFor(widget.difficulty, widget.level);
    final status = switch (_step) {
      _Step.ready => 'Watch $length colours light up, then tap them in the same order.',
      _Step.watch => 'Watch carefully…',
      _Step.copy => 'Your turn: tap ${_seq.length - _tapped} more',
      _Step.feedback => _lastRight
          ? 'Correct! Well done.'
          : 'Not quite. It was: ${_seq.map((i) => _pads[i].name).join(', ')}.',
      _Step.result => '',
    };

    return GameScaffold(
      game: GameId.colours,
      difficulty: widget.difficulty,
      level: widget.level,
      subtitle: 'Round ${_round + 1} of $total',
      mood: _step == _Step.watch ? EggMood.surprised : EggMood.happy,
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_step == _Step.ready)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
              onPressed: _startRound,
              icon: const Icon(Icons.play_arrow_rounded, size: 30),
              label: const Text('Start'),
            ),
          if (_step == _Step.feedback)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
              onPressed: _next,
              icon: Icon(_round + 1 < total ? Icons.arrow_forward_rounded : Icons.star_rounded),
              label: Text(_round + 1 < total ? 'Next round' : 'See my stars'),
            ),
          if (_step == _Step.copy)
            OutlinedButton.icon(
              onPressed: () {
                setState(() => _tapped = 0);
                _timer?.cancel();
                setState(() => _step = _Step.watch);
                _play(0);
              },
              icon: const Icon(Icons.replay_rounded),
              label: const Text('Show me again'),
            ),
        ],
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _step == _Step.feedback
                ? (_lastRight ? Colors.green : Colors.orange).withValues(alpha: 0.15)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(status,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 1.4,
          children: [
            for (var i = 0; i < _pads.length; i++)
              Semantics(
                button: true,
                excludeSemantics: true,
                onTap: () => _tap(i),
                label: _pads[i].name,
                child: GestureDetector(
                  onTap: () => _tap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    decoration: BoxDecoration(
                      color: _lit == i
                          ? Color.lerp(_pads[i].color, Colors.white, 0.45)
                          : _pads[i].color.withValues(alpha: _step == _Step.copy ? 1 : 0.75),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: _lit == i ? Colors.white : Colors.transparent,
                        width: 6,
                      ),
                      boxShadow: [
                        if (_lit == i)
                          BoxShadow(
                              color: _pads[i].color.withValues(alpha: 0.8), blurRadius: 24),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        _pads[i].name,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: i == 3 ? Colors.black87 : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
