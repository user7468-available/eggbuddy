import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/speech.dart';
import '../../core/widgets/egg_mascot.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';

/// Quiz, Odd one out, Quick math and Finish the saying: one question at a
/// time, big answer buttons, no timer.
class ChoiceGameScreen extends ConsumerStatefulWidget {
  const ChoiceGameScreen({
    super.key,
    required this.game,
    required this.difficulty,
    required this.level,
    this.generator,
  });

  final GameId game;
  final Difficulty difficulty;
  final int level;

  /// For tests: a generator with a fixed seed.
  final GameGenerator? generator;

  @override
  ConsumerState<ChoiceGameScreen> createState() => _ChoiceGameScreenState();
}

class _ChoiceGameScreenState extends ConsumerState<ChoiceGameScreen> {
  // Read once: ref cannot be used in dispose().
  late final Speech _speech;

  late final List<ChoiceRound> _rounds;
  int _index = 0;
  int _correct = 0;
  String? _picked;
  bool _finished = false;
  int _stars = 0;
  GameSuggestion? _suggestion;
  final _scroll = ScrollController();

  ChoiceRound get _round => _rounds[_index];

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechProvider.notifier);
    _rounds = (widget.generator ?? GameGenerator())
        .choiceRounds(widget.game, widget.difficulty, widget.level);
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  @override
  void dispose() {
    _scroll.dispose();
    _speech.stop();
    super.dispose();
  }

  void _read() {
    if (!mounted || _finished) return;
    final r = _round;
    // Word scramble: the jumbled letters are on screen; reading them out
    // would give a different sentence every time.
    final prompt = widget.game == GameId.scramble ? r.prompt.split('\n').first : r.prompt;
    ref.read(speechProvider.notifier).say(tr('{question} Is it {choices}?', {
      'question': prompt.replaceAll('\n', ' ').replaceAll('…', '...'),
      'choices': r.choices.join(tr(', or ')),
    }));
  }

  void _answer(String choice) {
    if (_picked != null) return;
    final right = choice == _round.answer;
    setState(() {
      _picked = choice;
      if (right) _correct++;
    });
    ref.read(speechProvider.notifier).say(
        right
            ? tr('Correct!')
            : tr('Not quite. The answer is {answer}.', {'answer': _round.answer}));
    // Bring the feedback into view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _next() async {
    if (_index + 1 < _rounds.length) {
      setState(() {
        _index++;
        _picked = null;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _read();
      return;
    }
    final percent = (_correct * 100 / _rounds.length).round();
    final stars = starsForPercent(percent);
    setState(() {
      _finished = true;
      _stars = stars;
    });
    final s = await finishLevel(ref,
        game: widget.game,
        difficulty: widget.difficulty,
        level: widget.level,
        stars: stars,
        score: percent);
    if (mounted) setState(() => _suggestion = s);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.game.color;

    if (_finished) {
      return GameScaffold(
        game: widget.game,
        difficulty: widget.difficulty,
        level: widget.level,
        subtitle: tr('All done!'),
        mood: _stars >= 1 ? EggMood.happy : EggMood.neutral,
        children: [
          GameResultView(
            game: widget.game,
            difficulty: widget.difficulty,
            level: widget.level,
            stars: _stars,
            summary: tr('{n} of {total} correct', {'n': _correct, 'total': _rounds.length}),
            suggestion: _suggestion,
          ),
        ],
      );
    }

    final r = _round;
    final answered = _picked != null;
    final right = _picked == r.answer;
    final isLast = _index + 1 == _rounds.length;

    return GameScaffold(
      game: widget.game,
      difficulty: widget.difficulty,
      level: widget.level,
      subtitle: tr('Question {n} of {total}', {'n': _index + 1, 'total': _rounds.length}),
      mood: !answered ? EggMood.neutral : (right ? EggMood.happy : EggMood.surprised),
      controller: _scroll,
      bottom: Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            // Narrow button: less side padding so the word fits on one line.
            style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10)),
            onPressed: _read,
            icon: const Icon(Icons.volume_up_rounded),
            label: Text(tr('Read')),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
            onPressed: answered ? _next : null,
            icon: Icon(isLast ? Icons.star_rounded : Icons.arrow_forward_rounded),
            label: Text(isLast ? tr('See my stars') : tr('Next')),
          ),
        ),
      ],
    ),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (_index + (answered ? 1 : 0)) / _rounds.length,
            minHeight: 12,
            color: c,
            backgroundColor: c.withValues(alpha: 0.2),
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Text(
              r.prompt,
              style: theme.textTheme.headlineSmall?.copyWith(height: 1.35),
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (final choice in r.choices) ...[
          _AnswerButton(
            text: choice,
            color: c,
            state: !answered
                ? _AnswerState.open
                : choice == r.answer
                    ? _AnswerState.right
                    : choice == _picked
                        ? _AnswerState.wrong
                        : _AnswerState.dim,
            onTap: () => _answer(choice),
          ),
          const SizedBox(height: 12),
        ],
        if (answered) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (right ? Colors.green : Colors.orange).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              [
                right
                    ? tr('Correct! Well done.')
                    : tr('Not quite. The answer is {answer}.', {'answer': r.answer}),
                ?r.explain,
              ].join('\n'),
              style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

enum _AnswerState { open, right, wrong, dim }

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.text,
    required this.color,
    required this.state,
    required this.onTap,
  });

  final String text;
  final Color color;
  final _AnswerState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, border, icon) = switch (state) {
      _AnswerState.open => (scheme.surface, color.withValues(alpha: 0.6), null),
      _AnswerState.right =>
        (Colors.green.withValues(alpha: 0.18), Colors.green, Icons.check_circle_rounded),
      _AnswerState.wrong =>
        (Colors.orange.withValues(alpha: 0.18), Colors.orange, Icons.cancel_rounded),
      _AnswerState.dim => (scheme.surface, scheme.outlineVariant, null),
    };
    return Semantics(
      button: true,
      excludeSemantics: true,
      onTap: state == _AnswerState.open ? onTap : null,
      label: text,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: state == _AnswerState.open ? onTap : null,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: border, width: 2.5),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: state == _AnswerState.dim
                          ? scheme.onSurface.withValues(alpha: 0.5)
                          : scheme.onSurface,
                    ),
                  ),
                ),
                if (icon != null) Icon(icon, color: border, size: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
