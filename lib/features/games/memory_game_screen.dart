import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/speech.dart';
import '../../core/widgets/egg_mascot.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';

enum _Phase { ready, study, recall, result }

/// Memory words with levels: study a few words, then pick them out.
class MemoryGameScreen extends ConsumerStatefulWidget {
  const MemoryGameScreen({
    super.key,
    required this.difficulty,
    required this.level,
    this.generator,
  });

  final Difficulty difficulty;
  final int level;
  final GameGenerator? generator;

  @override
  ConsumerState<MemoryGameScreen> createState() => _MemoryGameScreenState();
}

class _MemoryGameScreenState extends ConsumerState<MemoryGameScreen> {
  // Read once: ref cannot be used in dispose().
  late final Speech _speech;

  late final List<String> _words;
  late final List<String> _options;
  final _picked = <String>{};
  _Phase _phase = _Phase.ready;
  Timer? _timer;
  int _left = 0;
  int _right = 0;
  int _score = 0;
  int _stars = 0;
  GameSuggestion? _suggestion;

  int get _studySeconds => 6 + _words.length * 2;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechProvider.notifier);
    final set = (widget.generator ?? GameGenerator()).memorySet(widget.difficulty, widget.level);
    _words = set.words;
    _options = [...set.words, ...set.distractors]..shuffle(Random());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _speech.stop();
    super.dispose();
  }

  void _start() {
    setState(() {
      _phase = _Phase.study;
      _left = _studySeconds;
    });
    ref.read(speechProvider.notifier).say(tr('Remember these words: {words}', {'words': _words.join(', ')}));
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) _toRecall();
    });
  }

  void _toRecall() {
    _timer?.cancel();
    setState(() => _phase = _Phase.recall);
    ref.read(speechProvider.notifier).say(tr('Now tap the words you remember.'));
  }

  Future<void> _check() async {
    final words = _words.toSet();
    final right = _picked.where(words.contains).length;
    final wrong = _picked.length - right;
    // Wrong picks cancel right ones, so tapping everything does not win.
    final score = ((max(0, right - wrong) / words.length) * 100).round();
    final stars = starsForPercent(score);
    setState(() {
      _right = right;
      _score = score;
      _stars = stars;
      _phase = _Phase.result;
    });
    final s = await finishLevel(ref,
        game: GameId.memory,
        difficulty: widget.difficulty,
        level: widget.level,
        stars: stars,
        score: score);
    if (mounted) setState(() => _suggestion = s);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = GameId.memory.color;

    if (_phase == _Phase.result) {
      final wrongPicks = _picked.where((p) => !_words.contains(p)).length;
      return GameScaffold(
        game: GameId.memory,
        difficulty: widget.difficulty,
        level: widget.level,
        subtitle: tr('All done!'),
        mood: _stars >= 1 ? EggMood.happy : EggMood.neutral,
        children: [
          GameResultView(
            game: GameId.memory,
            difficulty: widget.difficulty,
            level: widget.level,
            stars: _stars,
            summary: tr('You found {n} of {total} words · {score}%',
                    {'n': _right, 'total': _words.length, 'score': _score}) +
                (wrongPicks == 0
                    ? ''
                    : '\n${wrongPicks == 1 ? tr('1 extra word picked') : tr('{n} extra words picked', {'n': wrongPicks})}'),
            suggestion: _suggestion,
            details: [
              const SizedBox(height: 10),
              for (final w in _words)
                ListTile(
                  dense: true,
                  leading: Icon(
                    _picked.contains(w) ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                    color: _picked.contains(w) ? Colors.green : theme.colorScheme.outline,
                    size: 28,
                  ),
                  title: Text(w, style: const TextStyle(fontSize: 20)),
                ),
            ],
          ),
        ],
      );
    }

    final body = switch (_phase) {
      _Phase.ready => <Widget>[
          Text(
            tr('I will show you {n} words for {seconds} seconds. Then you pick them out from a list.',
                {'n': _words.length, 'seconds': _studySeconds}),
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
            onPressed: _start,
            icon: const Icon(Icons.play_arrow_rounded, size: 30),
            label: Text(tr('I\'m ready')),
          ),
        ],
      _Phase.study => <Widget>[
          Center(child: Text('$_left', style: theme.textTheme.displaySmall?.copyWith(color: c))),
          const SizedBox(height: 12),
          for (final w in _words)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: c, width: 2),
                ),
                child: Text(w,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              ),
            ),
          OutlinedButton(onPressed: _toRecall, child: Text(tr('I remember them'))),
        ],
      _Phase.recall => <Widget>[
          Text(tr('Tap the {n} words you saw:', {'n': _words.length}), style: theme.textTheme.titleLarge),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final o in _options)
                FilterChip(
                  label: Text(o,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      )),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  showCheckmark: false,
                  side: BorderSide(
                    color: _picked.contains(o) ? c : theme.colorScheme.outlineVariant,
                    width: 3,
                  ),
                  selected: _picked.contains(o),
                  selectedColor: c.withValues(alpha: 0.35),
                  onSelected: (on) => setState(() => on ? _picked.add(o) : _picked.remove(o)),
                ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white),
            onPressed: _picked.isEmpty ? null : _check,
            icon: const Icon(Icons.check_rounded, size: 30),
            label: Text(tr('Check my answers')),
          ),
        ],
      _Phase.result => const <Widget>[],
    };

    return GameScaffold(
      game: GameId.memory,
      difficulty: widget.difficulty,
      level: widget.level,
      subtitle: switch (_phase) {
        _Phase.study => tr('Look carefully…'),
        _Phase.recall => tr('Which words did you see?'),
        _ => tr('{n} words to remember', {'n': _words.length}),
      },
      mood: _phase == _Phase.study ? EggMood.surprised : EggMood.happy,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
          ),
        ),
      ],
    );
  }
}
