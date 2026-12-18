import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/speech.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../data/providers.dart';
import 'game_content.dart';
import 'game_generator.dart';
import 'game_models.dart';
import 'game_progress.dart';
import 'game_ui.dart';

/// How Word scramble is answered: pick from choices, or type the word.
class ScrambleTyping extends Notifier<bool> {
  static const _key = 'scramble_typing';

  @override
  bool build() => ref.watch(sharedPreferencesProvider).getBool(_key) ?? false;

  Future<void> set(bool typing) async {
    state = typing;
    await ref.read(sharedPreferencesProvider).setBool(_key, typing);
  }
}

final scrambleTypingProvider = NotifierProvider<ScrambleTyping, bool>(
  ScrambleTyping.new,
);

/// Points for one word: right without help = 1, with a hint = 0.5, else 0.
double scrambleWordPoints({required bool solved, required bool hinted}) =>
    !solved ? 0 : (hinted ? 0.5 : 1);

/// Word scramble, typing version: tap the letter tiles or use the keyboard,
/// then press Check. Two tries per word, then the answer is shown.
class ScrambleTypeScreen extends ConsumerStatefulWidget {
  const ScrambleTypeScreen({
    super.key,
    required this.difficulty,
    required this.level,
    this.generator,
  });

  final Difficulty difficulty;
  final int level;
  final GameGenerator? generator;

  @override
  ConsumerState<ScrambleTypeScreen> createState() => _ScrambleTypeScreenState();
}

enum _WordState { typing, right, shown }

class _ScrambleTypeScreenState extends ConsumerState<ScrambleTypeScreen> {
  static const game = GameId.scramble;
  static const _tries = 2;

  late final List<String> _words;
  late final List<List<String>> _jumbles;
  final _text = TextEditingController();
  final _focus = FocusNode();
  late final Speech _speech;

  int _index = 0;
  double _points = 0;
  int _wrong = 0;
  bool _hinted = false;
  int _shake = 0;
  _WordState _state = _WordState.typing;
  bool _finished = false;
  int _stars = 0;
  GameSuggestion? _suggestion;

  String get _word => _words[_index];

  /// The word as tiles (letters, or Thai letters with their marks).
  List<String> get _tiles => letterUnits(_word);

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechProvider.notifier);
    final gen = widget.generator ?? GameGenerator();
    _words = gen.scrambleWords(widget.difficulty, widget.level);
    _jumbles = [for (final w in _words) gen.scrambled(w)];
    _text.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _speech.stop();
    super.dispose();
  }

  void _read() {
    if (!mounted || _finished) return;
    _speech.say(tr('Type the word hidden in these {n} letters.', {'n': _tiles.length}));
  }

  String get _typed => appLanguage == AppLanguage.en
      ? _text.text.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '')
      : _text.text.replaceAll(RegExp(r'[\s\p{P}]', unicode: true), '');

  List<String> get _typedTiles => letterUnits(_typed);

  /// Which jumbled tiles are used by what is typed so far.
  List<bool> get _used {
    final jumble = _jumbles[_index];
    final used = List<bool>.filled(jumble.length, false);
    for (final ch in _typedTiles) {
      for (var i = 0; i < jumble.length; i++) {
        if (!used[i] && jumble[i] == ch) {
          used[i] = true;
          break;
        }
      }
    }
    return used;
  }

  void _setText(String v) {
    _text.value = TextEditingValue(
      text: v,
      selection: TextSelection.collapsed(offset: v.length),
    );
  }

  void _tapTile(int i) {
    final full = _typedTiles.length >= _tiles.length;
    if (_state != _WordState.typing || _used[i] || full) return;
    _setText(_typed + _jumbles[_index][i]);
  }

  void _backspace() {
    if (_state != _WordState.typing || _typed.isEmpty) return;
    _setText((_typedTiles..removeLast()).join());
  }

  /// Keeps the right start of the word and adds the next right letter.
  void _hint() {
    if (_state != _WordState.typing) return;
    final typed = _typedTiles;
    final word = _tiles;
    var keep = 0;
    while (keep < typed.length && keep < word.length && typed[keep] == word[keep]) {
      keep++;
    }
    if (keep >= word.length) return;
    setState(() => _hinted = true);
    _setText(word.take(keep + 1).join());
    _speech.say(tr('The next letter is {letter}.', {'letter': word[keep]}));
  }

  void _check() {
    if (_state != _WordState.typing || _typed.isEmpty) return;
    if (_typed == _word) {
      final pts = scrambleWordPoints(solved: true, hinted: _hinted);
      setState(() {
        _state = _WordState.right;
        _points += pts;
      });
      _speech.say(tr('Correct! The word is {word}.', {'word': _word}));
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _wrong++;
      _shake++;
      if (_wrong >= _tries) _state = _WordState.shown;
    });
    _speech.say(
      _state == _WordState.shown
          ? tr('Not quite. The word was {word}.', {'word': _word})
          : tr('Not quite. Try again.'),
    );
  }

  Future<void> _next() async {
    if (_index + 1 < _words.length) {
      setState(() {
        _index++;
        _wrong = 0;
        _hinted = false;
        _state = _WordState.typing;
      });
      _setText('');
      _read();
      return;
    }
    final percent = (_points * 100 / _words.length).round();
    final stars = starsForPercent(percent);
    setState(() {
      _finished = true;
      _stars = stars;
    });
    final s = await finishLevel(
      ref,
      game: game,
      difficulty: widget.difficulty,
      level: widget.level,
      stars: stars,
      score: percent,
    );
    if (mounted) setState(() => _suggestion = s);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = game.color;
    final scheme = theme.colorScheme;

    if (_finished) {
      final whole = _points == _points.roundToDouble();
      return GameScaffold(
        game: game,
        difficulty: widget.difficulty,
        level: widget.level,
        subtitle: tr('All done!'),
        mood: _stars >= 1 ? EggMood.happy : EggMood.neutral,
        children: [
          GameResultView(
            game: game,
            difficulty: widget.difficulty,
            level: widget.level,
            stars: _stars,
            summary: tr('{n} of {total} words', {
                  'n': whole ? _points.toInt() : _points,
                  'total': _words.length,
                }) +
                (whole ? '' : '\n${tr('(hints count as half)')}'),
            suggestion: _suggestion,
          ),
        ],
      );
    }

    final jumble = _jumbles[_index];
    final used = _used;
    final typed = _typedTiles;
    final word = _tiles;
    final done = _state != _WordState.typing;
    final isLast = _index + 1 == _words.length;
    final tile = min(
      54.0,
      (MediaQuery.sizeOf(context).width - 36 - 6 * 9) / 10,
    );

    return GameScaffold(
      game: game,
      difficulty: widget.difficulty,
      level: widget.level,
      subtitle: tr('Word {n} of {total} · type it', {'n': _index + 1, 'total': _words.length}),
      mood: _state == _WordState.right
          ? EggMood.happy
          : (_wrong > 0 ? EggMood.surprised : EggMood.neutral),
      bottom: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('type-hint'),
              onPressed: done ? null : _hint,
              icon: const Icon(Icons.lightbulb_rounded),
              label: Text(tr('Hint')),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: done
                ? FilledButton.icon(
                    key: const Key('type-next'),
                    style: FilledButton.styleFrom(
                      backgroundColor: c,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _next,
                    icon: Icon(
                      isLast ? Icons.star_rounded : Icons.arrow_forward_rounded,
                    ),
                    label: Text(isLast ? tr('See my stars') : tr('Next')),
                  )
                : FilledButton.icon(
                    key: const Key('type-check'),
                    style: FilledButton.styleFrom(
                      backgroundColor: c,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: typed.isEmpty ? null : _check,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(tr('Check')),
                  ),
          ),
        ],
      ),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (_index + (done ? 1 : 0)) / _words.length,
            minHeight: 12,
            color: c,
            backgroundColor: c.withValues(alpha: 0.2),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          tr('Which word is hidden here?'),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < jumble.length; i++)
              _LetterTile(
                key: Key('letter-$i'),
                letter: jumble[i],
                size: tile,
                color: c,
                used: used[i],
                onTap: () => _tapTile(i),
              ),
          ],
        ),
        const SizedBox(height: 18),
        _Shake(
          key: ValueKey(_shake),
          active: _shake > 0,
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < word.length; i++)
                Container(
                  width: tile,
                  height: tile * 1.15,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 4,
                        color: _state == _WordState.right
                            ? Colors.green
                            : (_wrong > 0 ? Colors.orange : c),
                      ),
                    ),
                  ),
                  child: Text(
                    _state == _WordState.shown
                        ? word[i]
                        : (i < typed.length ? typed[i] : ''),
                    style: TextStyle(
                      fontSize: tile * 0.55,
                      fontWeight: FontWeight.w900,
                      color: _state == _WordState.shown
                          ? Colors.orange.shade800
                          : scheme.onSurface,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          appLanguage == AppLanguage.zh
              ? tr('{n} letters · tap the letters', {'n': word.length})
              : tr('{n} letters · tap the letters or use the keyboard', {'n': word.length}),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('type-field'),
                controller: _text,
                focusNode: _focus,
                enabled: !done,
                // Chinese is answered with the tiles (typing it needs pinyin).
                readOnly: appLanguage == AppLanguage.zh,
                showCursor: appLanguage != AppLanguage.zh,
                maxLength: appLanguage == AppLanguage.en ? _word.length : null,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(switch (appLanguage) {
                    AppLanguage.en => RegExp('[A-Za-z]'),
                    AppLanguage.th => RegExp('[\u0E00-\u0E7F]'),
                    AppLanguage.zh => RegExp('[\u4E00-\u9FFF]'),
                  }),
                ],
                onSubmitted: (_) => _check(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: appLanguage == AppLanguage.zh ? tr('Tap the tiles') : tr('Type here'),
                  prefixIcon: const Icon(Icons.keyboard_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filledTonal(
              key: const Key('type-backspace'),
              iconSize: 30,
              tooltip: tr('Remove last letter'),
              onPressed: done || typed.isEmpty ? null : _backspace,
              icon: const Icon(Icons.backspace_rounded),
            ),
          ],
        ),
        if (_wrong > 0 || done) ...[
          const SizedBox(height: 14),
          Container(
            key: const Key('type-message'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (_state == _WordState.right ? Colors.green : Colors.orange)
                  .withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              switch (_state) {
                _WordState.right =>
                  _hinted
                      ? tr('Correct! The word is {word}. (Hint used: half a point.)', {'word': _word})
                      : tr('Correct! The word is {word}.', {'word': _word}),
                _WordState.shown => tr('Not quite. The word was {word}.', {'word': _word}),
                _WordState.typing =>
                  tr('Not quite. Try again ({n} try left) or press Hint.', {'n': _tries - _wrong}),
              },
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _LetterTile extends StatelessWidget {
  const _LetterTile({
    super.key,
    required this.letter,
    required this.size,
    required this.color,
    required this.used,
    required this.onTap,
  });

  final String letter;
  final double size;
  final Color color;
  final bool used;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: !used,
      label: used ? '$letter, used' : letter,
      excludeSemantics: true,
      child: Material(
        color: used
            ? Colors.grey.withValues(alpha: 0.18)
            : color.withValues(alpha: dark ? 0.35 : 0.16),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: used ? null : onTap,
          child: SizedBox(
            width: size,
            height: size * 1.15,
            child: Center(
              child: Text(
                letter,
                style: TextStyle(
                  fontSize: size * 0.55,
                  fontWeight: FontWeight.w900,
                  color: used
                      ? Colors.grey
                      : (dark
                            ? Colors.white
                            : Color.lerp(color, Colors.black, 0.35)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shakes its child side to side once (wrong answer).
class _Shake extends StatelessWidget {
  const _Shake({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!active) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 450),
      builder: (context, t, child) => Transform.translate(
        offset: Offset(sin(t * pi * 6) * 12 * (1 - t), 0),
        child: child,
      ),
      child: child,
    );
  }
}
