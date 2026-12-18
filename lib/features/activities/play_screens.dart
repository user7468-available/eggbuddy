import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/speech.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../data/models/activity.dart';
import '../home/home_shell.dart';
import '../home/tabs.dart';
import '../robot/ble_protocol.dart';
import '../robot/robot_controller.dart';
import 'activities_controller.dart';
import 'activities_page.dart';

/// Shared frame for the three activity screens.
class _PlayScaffold extends StatelessWidget {
  const _PlayScaffold({
    required this.activity,
    required this.children,
    this.mood = EggMood.happy,
  });
  final Activity activity;
  final List<Widget> children;
  final EggMood mood;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        leading: IconButton(
          iconSize: 32,
          tooltip: tr('Back'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(activity.kind.displayName),
      ),
      body: WarmBackground(
        accent: activity.kind.color,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
            children: [
              GradientHeader(
                title: activity.title,
                subtitle: activity.intro,
                accent: activity.kind.color,
                icon: activity.kind.icon,
                mood: mood,
              ),
              const SizedBox(height: 22),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- question

class QuestionScreen extends ConsumerStatefulWidget {
  const QuestionScreen({super.key, required this.activity});
  final Activity activity;

  @override
  ConsumerState<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends ConsumerState<QuestionScreen> {
  // Read once: ref cannot be used in dispose().
  late final Speech _speech;

  final _answer = TextEditingController();
  String? _reply;
  bool _thinking = false;
  bool _showHint = false;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  @override
  void dispose() {
    _answer.dispose();
    _speech.stop();
    super.dispose();
  }

  void _read() => ref.read(speechProvider.notifier).say(widget.activity.prompt);

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    setState(() => _thinking = true);
    final reply = await ref
        .read(activitiesProvider.notifier)
        .chatReply(widget.activity.prompt, _answer.text);
    if (!mounted) return;
    setState(() {
      _thinking = false;
      _reply = reply ?? tr('Thank you for sharing that with me!');
    });
    ref.read(speechProvider.notifier).say(_reply!);
  }

  Future<void> _done() async {
    await ref.read(activitiesProvider.notifier).recordResult(widget.activity, completed: true);
    ref.read(robotControllerProvider.notifier).send(RobotCommand.wiggle);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = widget.activity;
    return _PlayScaffold(
      activity: a,
      mood: _reply != null ? EggMood.happy : EggMood.neutral,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(a.prompt,
                    style: theme.textTheme.headlineSmall?.copyWith(height: 1.35)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _read,
                      icon: const Icon(Icons.volume_up_rounded),
                      label: Text(tr('Read aloud')),
                    ),
                    if (a.hint != null)
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _showHint = !_showHint),
                        icon: const Icon(Icons.lightbulb_rounded),
                        label: Text(_showHint ? tr('Hide hint') : tr('Hint')),
                      ),
                  ],
                ),
                if (_showHint && a.hint != null) ...[
                  const SizedBox(height: 12),
                  Text(a.hint!, style: theme.textTheme.bodyLarge),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(tr('Say your answer out loud, or type it here:'),
            style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        TextField(
          controller: _answer,
          minLines: 2,
          maxLines: 5,
          style: const TextStyle(fontSize: 20),
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: tr('My answer…')),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _thinking ? null : _send,
          icon: _thinking
              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3))
              : const Icon(Icons.send_rounded),
          label: Text(tr('Tell EggBuddy')),
        ),
        if (_reply != null) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: a.kind.color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const EggMascot(size: 54, animate: false),
                const SizedBox(width: 12),
                Expanded(child: Text(_reply!, style: theme.textTheme.bodyLarge)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: a.kind.color),
          onPressed: _done,
          icon: const Icon(Icons.check_circle_rounded, size: 30),
          label: Text(tr('Done')),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ memory

enum _MemoryPhase { ready, study, recall, result }

class MemoryScreen extends ConsumerStatefulWidget {
  const MemoryScreen({super.key, required this.activity});
  final Activity activity;

  @override
  ConsumerState<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends ConsumerState<MemoryScreen> {
  // Read once: ref cannot be used in dispose().
  late final Speech _speech;

  _MemoryPhase _phase = _MemoryPhase.ready;
  late final List<String> _options;
  final _picked = <String>{};
  Timer? _timer;
  int _left = 0;
  int _score = 0;

  int get _studySeconds => 6 + widget.activity.words.length * 2;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechProvider.notifier);
    _options = [...widget.activity.words, ...widget.activity.distractors]..shuffle(Random());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _speech.stop();
    super.dispose();
  }

  void _startStudy() {
    setState(() {
      _phase = _MemoryPhase.study;
      _left = _studySeconds;
    });
    ref.read(speechProvider.notifier).say(
        tr('Remember these words: {words}', {'words': widget.activity.words.join(', ')}));
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        t.cancel();
        setState(() => _phase = _MemoryPhase.recall);
        ref.read(speechProvider.notifier).say(tr('Now tap the words you remember.'));
      }
    });
  }

  Future<void> _check() async {
    final words = widget.activity.words.toSet();
    final right = _picked.where(words.contains).length;
    final wrong = _picked.length - right;
    final score = ((max(0, right - wrong) / words.length) * 100).round();
    setState(() {
      _score = score;
      _phase = _MemoryPhase.result;
    });
    final speech = ref.read(speechProvider.notifier);
    speech.say(score >= 80
        ? tr('Wonderful! You remembered {n} words.', {'n': right})
        : tr('Good try! You remembered {n} words.', {'n': right}));
    if (score >= 50) {
      ref.read(robotControllerProvider.notifier).send(RobotCommand.wiggle);
    }
    await ref
        .read(activitiesProvider.notifier)
        .recordResult(widget.activity, completed: true, score: score);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = widget.activity;
    final c = a.kind.color;

    final body = switch (_phase) {
      _MemoryPhase.ready => <Widget>[
          Text(
              tr('I will show you {n} words for {seconds} seconds. Then you pick them out from a list.',
                  {'n': a.words.length, 'seconds': _studySeconds}),
              style: theme.textTheme.bodyLarge),
          const SizedBox(height: 22),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: c),
            onPressed: _startStudy,
            icon: const Icon(Icons.play_arrow_rounded, size: 30),
            label: Text(tr('I\'m ready')),
          ),
        ],
      _MemoryPhase.study => <Widget>[
          Center(
            child: Text('$_left',
                style: theme.textTheme.displaySmall?.copyWith(color: c)),
          ),
          const SizedBox(height: 12),
          for (final w in a.words)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 22),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: c, width: 2),
                ),
                child: Text(w,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
              ),
            ),
        ],
      _MemoryPhase.recall => <Widget>[
          Text(tr('Tap the words you saw:'), style: theme.textTheme.titleLarge),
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
                        // Keep dark text when selected (default turns pale).
                        color: theme.colorScheme.onSurface,
                      )),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  // No checkmark and a fixed border width: anything that
                  // changes the chip's size shifts the other words, so shaky
                  // fingers hit the wrong one.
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
            style: FilledButton.styleFrom(backgroundColor: c),
            onPressed: _picked.isEmpty ? null : _check,
            icon: const Icon(Icons.check_rounded, size: 30),
            label: Text(tr('Check my answers')),
          ),
        ],
      _MemoryPhase.result => <Widget>[
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Icon(
                    i < (_score >= 90 ? 3 : _score >= 60 ? 2 : _score > 0 ? 1 : 0)
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 64,
                    color: const Color(0xFFFFB300),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Center(child: Text('$_score%', style: theme.textTheme.displaySmall)),
          const SizedBox(height: 16),
          for (final w in a.words)
            ListTile(
              leading: Icon(
                _picked.contains(w) ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                color: _picked.contains(w) ? Colors.green : theme.colorScheme.outline,
                size: 30,
              ),
              title: Text(w, style: const TextStyle(fontSize: 22)),
            ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c),
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Finish')),
          ),
        ],
    };

    return _PlayScaffold(
      activity: a,
      mood: _phase == _MemoryPhase.result
          ? (_score >= 60 ? EggMood.happy : EggMood.neutral)
          : (_phase == _MemoryPhase.study ? EggMood.surprised : EggMood.happy),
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

// ---------------------------------------------------------------- exercise

class ExerciseScreen extends ConsumerStatefulWidget {
  const ExerciseScreen({super.key, required this.activity});
  final Activity activity;

  @override
  ConsumerState<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends ConsumerState<ExerciseScreen> {
  // Read once: ref cannot be used in dispose().
  late final Speech _speech;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(speechProvider.notifier);
  }

  int _step = -1; // -1 = not started
  int _left = 0;
  bool _paused = false;
  bool _finished = false;
  Timer? _timer;

  List<ExerciseStep> get _steps => widget.activity.steps;

  @override
  void dispose() {
    _timer?.cancel();
    _speech.stop();
    super.dispose();
  }

  void _go(int i) {
    _timer?.cancel();
    if (i >= _steps.length) {
      _finish();
      return;
    }
    setState(() {
      _step = i;
      _left = _steps[i].seconds;
      _paused = false;
    });
    ref.read(speechProvider.notifier).say(_steps[i].text);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _paused) return;
      setState(() => _left--);
      if (_left <= 0) _go(_step + 1);
    });
  }

  Future<void> _finish() async {
    _timer?.cancel();
    setState(() => _finished = true);
    ref.read(speechProvider.notifier).say(tr('All done. Well done!'));
    ref.read(robotControllerProvider.notifier).send(RobotCommand.wiggle);
    await ref.read(activitiesProvider.notifier).recordResult(widget.activity, completed: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = widget.activity;
    final c = a.kind.color;
    final total = _steps.length;

    final List<Widget> content;
    if (_finished) {
      content = [
        const Center(child: EggMascot(size: 120)),
        const SizedBox(height: 12),
        Text(tr('All done! Well done.'),
            textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 22),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c),
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Finish')),
        ),
      ];
    } else if (_step < 0) {
      content = [
        for (var i = 0; i < total; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: c,
              child: Text('${i + 1}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            title: Text(_steps[i].text, style: const TextStyle(fontSize: 18)),
            subtitle: Text(tr('{n} seconds', {'n': _steps[i].seconds})),
          ),
        const SizedBox(height: 18),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: c),
          onPressed: () => _go(0),
          icon: const Icon(Icons.play_arrow_rounded, size: 30),
          label: Text(tr('Start')),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.pop(context);
            ProviderScope.containerOf(context, listen: false)
                .read(homeTabProvider.notifier)
                .go(HomeTab.vision);
          },
          icon: const Icon(Icons.visibility_rounded),
          label: Text(tr('Count reps with camera')),
        ),
      ];
    } else {
      final s = _steps[_step];
      content = [
        Text(tr('Step {n} of {total}', {'n': _step + 1, 'total': total}), style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (_step + 1) / total,
            minHeight: 12,
            color: c,
          ),
        ),
        const SizedBox(height: 22),
        Text(s.text, style: theme.textTheme.headlineSmall?.copyWith(height: 1.35)),
        const SizedBox(height: 26),
        Center(
          child: SizedBox(
            width: 150,
            height: 150,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: _left / s.seconds,
                  strokeWidth: 12,
                  color: c,
                  backgroundColor: c.withValues(alpha: 0.2),
                ),
                Center(
                  child: Text('$_left',
                      style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 26),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _paused = !_paused),
                icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                label: Text(_paused ? tr('Go on') : tr('Pause')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: c),
                onPressed: () => _go(_step + 1),
                icon: const Icon(Icons.skip_next_rounded),
                label: Text(_step + 1 == total ? tr('Finish') : tr('Next')),
              ),
            ),
          ],
        ),
      ];
    }

    return _PlayScaffold(
      activity: a,
      mood: _finished ? EggMood.happy : EggMood.neutral,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content),
          ),
        ),
        const SizedBox(height: 16),
        Text(tr('Stop if anything hurts or you feel dizzy.'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
