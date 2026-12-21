import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/speech.dart';
import '../../core/theme.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../core/widgets/web_notice.dart';
import '../home/home_shell.dart';
import '../home/tabs.dart';
import '../robot/fullscreen_kit.dart';
import '../robot/mjpeg.dart';
import '../robot/robot_controller.dart';
import '../robot/robot_page.dart';
import 'follow_logic.dart';
import 'pose_logic.dart';
import 'vision_controller.dart';

class VisionPage extends ConsumerStatefulWidget {
  const VisionPage({super.key});

  @override
  ConsumerState<VisionPage> createState() => _VisionPageState();
}

class _VisionPageState extends ConsumerState<VisionPage> {
  bool _dialogOpen = false;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const _WebVisionPreview();
    // Turn the phone camera off when the user leaves this tab.
    ref.listen(homeTabProvider, (_, tab) {
      final v = ref.read(visionControllerProvider);
      if (tab != HomeTab.vision && v.running && v.source == VisionSource.phone) {
        ref.read(visionControllerProvider.notifier).stop();
      }
      // "Face me" only runs while the Vision or Robot tab is open.
      final camTab = tab == HomeTab.vision || tab == HomeTab.robot;
      if (!camTab && v.followOn) {
        ref.read(visionControllerProvider.notifier).setFollow(false);
      } else if (camTab) {
        ref.read(visionControllerProvider.notifier).checkAutoFollow();
      }
    });
    ref.listen(visionControllerProvider.select((s) => s.fallAlert), (_, alert) {
      if (alert != null && !_dialogOpen) _showFallDialog();
    });

    final v = ref.watch(visionControllerProvider);
    final ctrl = ref.read(visionControllerProvider.notifier);
    final theme = Theme.of(context);

    return PageScaffold(
      title: tr('Vision'),
      header: GradientHeader(
        title: tr('Move and smile'),
        subtitle: v.running
            ? (v.mood != null ? v.mood!.mood.lookLine : tr('Watching…'))
            : tr('Exercise with me and I\'ll keep you safe'),
        accent: EggColors.vision,
        mood: v.eggMood,
      ),
      children: [
        _SourcePicker(source: v.source, onChanged: ctrl.setSource),
        const SizedBox(height: 14),
        if (v.error != null) ...[
          _ErrorBox(text: v.error!, showSettings: v.permissionBlocked),
          const SizedBox(height: 14),
        ],
        _Preview(state: v, camera: ctrl.camera),
        if (v.running && v.debug != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              v.debug!,
              key: const Key('vision-debug'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
            ),
          ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: v.running ? theme.colorScheme.error : EggColors.vision,
                ),
                onPressed: v.starting ? null : (v.running ? ctrl.stop : ctrl.start),
                icon: v.starting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                    : Icon(v.running ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 30),
                label: Text(v.running ? tr('Stop') : tr('Start')),
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filledTonal(
              key: const Key('vision-reset'),
              iconSize: 30,
              padding: const EdgeInsets.all(16),
              tooltip: tr('Reset camera (turn off and on again)'),
              onPressed: v.starting || !v.running ? null : ctrl.restart,
              icon: const Icon(Icons.refresh_rounded),
            ),
            if (v.source == VisionSource.phone) ...[
              const SizedBox(width: 10),
              IconButton.filledTonal(
                iconSize: 30,
                padding: const EdgeInsets.all(16),
                tooltip: tr('Switch camera'),
                onPressed: ctrl.flipCamera,
                icon: const Icon(Icons.cameraswitch_rounded),
              ),
            ],
          ],
        ),
        const SizedBox(height: 22),
        SectionTitle(tr('Exercise'), color: EggColors.vision),
        _ExerciseCard(state: v),
        const SizedBox(height: 22),
        SectionTitle(tr('How you look'), color: EggColors.vision),
        _MoodCard(state: v),
        const SizedBox(height: 22),
        SectionTitle(tr('Face me'), color: EggColors.vision),
        _FollowCard(state: v),
        const SizedBox(height: 22),
        SectionTitle(tr('Hand signals'), color: EggColors.vision),
        _GestureCard(state: v),
        const SizedBox(height: 22),
        const _SafetyNote(),
      ],
    );
  }

  Future<void> _showFallDialog() async {
    _dialogOpen = true;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _FallDialog(),
    );
    _dialogOpen = false;
    ref.read(visionControllerProvider.notifier).dismissFall(ok: ok ?? false);
  }
}

/// Web preview: MediaPipe runs only in the phone app, so explain the features.
class _WebVisionPreview extends StatelessWidget {
  const _WebVisionPreview();

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: tr('Vision'),
      header: GradientHeader(
        title: tr('Move and smile'),
        subtitle: tr('Exercise with me and I\'ll keep you safe'),
        accent: EggColors.vision,
        mood: EggMood.happy,
      ),
      children: [
        WebOnlyNotice(
          text: tr('Web preview: the camera features use Google MediaPipe on the phone, so they run in the Android and iPhone app.'),
        ),
        const SizedBox(height: 18),
        FeatureTile(
          icon: Icons.fitness_center_rounded,
          color: EggColors.vision,
          title: tr('Counts your reps'),
          subtitle: tr('Sit-to-stand and arm raises, with friendly tips out loud'),
        ),
        const SizedBox(height: 12),
        FeatureTile(
          icon: Icons.mood_rounded,
          color: EggColors.yolkDeep,
          title: tr('Notices your mood'),
          subtitle: tr('Happy, calm or sleepy — from your smile and eyes'),
        ),
        const SizedBox(height: 12),
        FeatureTile(
          icon: Icons.back_hand_rounded,
          color: EggColors.sky,
          title: tr('Arm signals drive the robot'),
          subtitle: tr('Hands up = stop, one hand up = come here'),
        ),
        const SizedBox(height: 12),
        FeatureTile(
          icon: Icons.health_and_safety_rounded,
          color: EggColors.coral,
          title: tr('Fall watch'),
          subtitle: tr('Asks "Are you okay?" if it sees a fall'),
        ),
      ],
    );
  }
}

class _SourcePicker extends StatelessWidget {
  const _SourcePicker({required this.source, required this.onChanged});
  final VisionSource source;
  final ValueChanged<VisionSource> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<VisionSource>(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(0, 60),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      segments: [
        ButtonSegment(
          value: VisionSource.phone,
          icon: const Icon(Icons.phone_android_rounded),
          label: Text(tr('Phone camera')),
        ),
        ButtonSegment(
          value: VisionSource.robot,
          icon: const Icon(Icons.egg_rounded),
          label: Text(tr('Robot camera')),
        ),
      ],
      selected: {source},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.text, this.showSettings = false});
  final String text;
  final bool showSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: scheme.onErrorContainer)),
          if (showSettings) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: AppPermissions.openSettings,
              icon: const Icon(Icons.settings_rounded),
              label: Text(tr('Open settings')),
            ),
          ],
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.state, required this.camera});
  final VisionState state;
  final CameraController? camera;

  @override
  Widget build(BuildContext context) {
    final overlay = skeletonOverlay(state);
    void full() => openFullScreen(context, const VisionFullScreen());

    if (state.source == VisionSource.robot) {
      return Consumer(
        builder: (context, ref, _) => CamCard(
          overlay: overlay,
          onFullScreen: full,
          onReset: ref.read(visionControllerProvider.notifier).restart,
        ),
      );
    }

    final cam = camera;
    Widget content;
    if (state.cameraReady && cam != null && cam.value.isInitialized) {
      content = AspectRatio(
        aspectRatio: 1 / cam.value.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CameraPreview(cam),
            overlay,
            Positioned(
              right: 10,
              bottom: 10,
              child: OverlayIconButton(
                key: const Key('vision-fullscreen'),
                icon: Icons.fullscreen_rounded,
                tooltip: tr('Full screen'),
                onPressed: full,
              ),
            ),
          ],
        ),
      );
    } else {
      content = AspectRatio(
        aspectRatio: 3 / 4,
        child: Container(
          color: const Color(0xFF1E1B26),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.accessibility_new_rounded, size: 64, color: Colors.white70),
                const SizedBox(height: 10),
                Text(tr('Tap Start, then stand so\nyour whole body is visible'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 18)),
              ],
            ),
          ),
        ),
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: Center(child: content),
      ),
    );
  }
}

/// Skeleton, hands and face drawn over the camera picture.
Widget skeletonOverlay(VisionState state) => CustomPaint(
      painter: SkeletonPainter(
        body: state.body,
        hands: state.hands,
        face: state.facePoints,
        mirror: state.source == VisionSource.phone &&
            mirrorPhoneSkeleton(
              ios: defaultTargetPlatform == TargetPlatform.iOS,
              frontCamera: state.frontCamera,
            ),
        good: state.lastRepGood,
        followX: state.followOn ? (state.follow?.x ?? -1) : null,
      ),
    );

/// Vision in full screen: the camera with skeleton, rep count and the
/// robot's movement buttons on top. The robot camera turns the screen
/// sideways; the phone camera follows however the phone is held.
class VisionFullScreen extends ConsumerWidget {
  const VisionFullScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(visionControllerProvider);
    final ctrl = ref.read(visionControllerProvider.notifier);
    final robotCam = v.source == VisionSource.robot;
    final overlay = skeletonOverlay(v);

    Widget picture;
    if (robotCam) {
      final cam = ref.watch(espCamProvider);
      picture = AspectRatio(
        aspectRatio: 4 / 3,
        child: cam.frame != null && cam.status == CamStatus.live
            ? Stack(fit: StackFit.expand, children: [
                Image.memory(cam.frame!,
                    gaplessPlayback: true, fit: BoxFit.contain),
                if (v.running) overlay,
              ])
            : const _FullScreenHint(),
      );
    } else {
      final cam = ctrl.camera;
      picture = v.cameraReady && cam != null && cam.value.isInitialized
          ? AspectRatio(
              aspectRatio: MediaQuery.orientationOf(context) ==
                      Orientation.landscape
                  ? cam.value.aspectRatio
                  : 1 / cam.value.aspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [CameraPreview(cam), overlay],
              ),
            )
          : const _FullScreenHint();
    }

    return CameraFullScreen(
      forceLandscape: robotCam,
      // The phone camera is not on the robot, so no movement buttons.
      drive: robotCam,
      picture: picture,
      status: [
        if (v.exercise != ExerciseType.none)
          OverlayChip(
            key: const Key('fs-reps'),
            child: Text('${v.exercise.label}: ${v.reps}'
                '${v.feedback != null ? '  ·  ${v.feedback}' : ''}'),
          ),
        if (v.mood != null)
          OverlayChip(child: Text(v.mood!.mood.shownLabel)),
        if (v.followOn)
          OverlayChip(key: const Key('fs-follow'), child: Text(tr('Face me is on'))),
      ],
      actions: [
        OverlayButton(
          icon: v.running ? Icons.stop_rounded : Icons.play_arrow_rounded,
          label: v.running ? tr('Stop') : tr('Start'),
          color: v.running ? const Color(0xFFE53935) : null,
          onPressed: v.starting ? null : (v.running ? ctrl.stop : ctrl.start),
        ),
        OverlayButton(
          key: const Key('fs-reset'),
          icon: Icons.refresh_rounded,
          label: tr('Reset'),
          onPressed: v.starting || !v.running ? null : ctrl.restart,
        ),
        if (robotCam) FollowOverlayButton(state: v),
        if (!robotCam)
          OverlayButton(
            icon: Icons.cameraswitch_rounded,
            label: tr('Flip camera'),
            onPressed: v.running ? ctrl.flipCamera : null,
          ),
      ],
    );
  }
}

class _FullScreenHint extends StatelessWidget {
  const _FullScreenHint();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(tr('Tap Start to turn the camera on'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 20)),
      ),
    );
  }
}

/// Draws the detected skeleton over the camera image.
class SkeletonPainter extends CustomPainter {
  SkeletonPainter({
    required this.body,
    required this.mirror,
    required this.good,
    this.hands = const [],
    this.face,
    this.followX,
  });
  final Body? body;

  /// "Face me" is on: where the person is (0-1), or a negative value when
  /// nobody is seen. Draws the middle band the robot aims for.
  final double? followX;

  /// MediaPipe hands (21 points each) and face (478 points).
  final List<HandPts> hands;
  final List<Pt>? face;
  final bool mirror;
  final bool good;

  static const _bones = [
    (Lm.leftShoulder, Lm.rightShoulder),
    (Lm.leftShoulder, Lm.leftElbow),
    (Lm.leftElbow, Lm.leftWrist),
    (Lm.rightShoulder, Lm.rightElbow),
    (Lm.rightElbow, Lm.rightWrist),
    (Lm.leftShoulder, Lm.leftHip),
    (Lm.rightShoulder, Lm.rightHip),
    (Lm.leftHip, Lm.rightHip),
    (Lm.leftHip, Lm.leftKnee),
    (Lm.leftKnee, Lm.leftAnkle),
    (Lm.rightHip, Lm.rightKnee),
    (Lm.rightKnee, Lm.rightAnkle),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    Offset o(Pt p) => Offset((mirror ? 1 - p.x : p.x) * size.width, p.y * size.height);
    _paintFollow(canvas, size);
    _paintFace(canvas, o);
    _paintHands(canvas, o);
    final b = body;
    if (b == null) return;
    final color = good ? const Color(0xFF7CF5E4) : const Color(0xFFFFB300);
    final line = Paint()
      ..color = color
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final thin = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final dot = Paint()..color = Colors.white;
    // Unsure points are drawn small and grey, to show where ML Kit guessed.
    final unsure = Paint()..color = Colors.white38;

    if (b.all.length == poseLandmarkCount) {
      // Full MediaPipe-style skeleton: face, hands, body and feet (33 points).
      for (final c in poseConnections) {
        final pa = b.all[c.$1], pc = b.all[c.$2];
        if (pa.conf >= Body.minConf && pc.conf >= Body.minConf) {
          canvas.drawLine(o(pa), o(pc), isFaceConnection(c) ? thin : line);
        }
      }
      for (final p in b.all) {
        if (p.conf >= Body.minConf) {
          canvas.drawCircle(o(p), 5, dot);
        } else {
          canvas.drawCircle(o(p), 3, unsure);
        }
      }
      return;
    }

    for (final (a, c) in _bones) {
      final pa = b[a], pc = b[c];
      if (pa != null && pc != null) canvas.drawLine(o(pa), o(pc), line);
    }
    for (final p in b.points.values) {
      if (p.conf >= Body.minConf) {
        canvas.drawCircle(o(p), 6, dot);
      } else {
        canvas.drawCircle(o(p), 3, unsure);
      }
    }
  }

  void _paintFollow(Canvas canvas, Size size) {
    final x = followX;
    if (x == null) return;
    // The robot stands still while the person is inside this band.
    const half = 0.15;
    canvas.drawRect(
      Rect.fromLTRB((0.5 - half) * size.width, 0, (0.5 + half) * size.width, size.height),
      Paint()..color = const Color(0x22FFFFFF),
    );
    final mid = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), mid);
    if (x < 0) return;
    final px = (mirror ? 1 - x : x) * size.width;
    final ring = Paint()
      ..color = const Color(0xFFFFB300)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    canvas.drawCircle(Offset(px, size.height * 0.12), 16, ring);
    canvas.drawLine(Offset(px, size.height * 0.12 + 16), Offset(px, size.height), ring..strokeWidth = 3);
  }

  void _paintFace(Canvas canvas, Offset Function(Pt) o) {
    final f = face;
    if (f == null || f.length < faceLandmarkCount) return;
    final line = Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final (a, c) in faceContourConnections) {
      canvas.drawLine(o(f[a]), o(f[c]), line);
    }
    final dot = Paint()..color = const Color(0x66B9F6CA);
    for (final p in f) {
      canvas.drawCircle(o(p), 1, dot);
    }
  }

  void _paintHands(Canvas canvas, Offset Function(Pt) o) {
    for (final h in hands) {
      if (h.points.length < handLandmarkCount) continue;
      // Like MediaPipe's hand drawing: green bones, red joints.
      final line = Paint()
        ..color = h.isLeft ? const Color(0xFF00E676) : const Color(0xFF76FF03)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      final joint = Paint()..color = const Color(0xFFFF1744);
      for (final (a, c) in handConnections) {
        canvas.drawLine(o(h.points[a]), o(h.points[c]), line);
      }
      for (final p in h.points) {
        canvas.drawCircle(o(p), 4, joint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant SkeletonPainter old) =>
      old.body != body ||
      old.mirror != mirror ||
      old.good != good ||
      old.hands != hands ||
      old.face != face ||
      old.followX != followX;
}

class _ExerciseCard extends ConsumerWidget {
  const _ExerciseCard({required this.state});
  final VisionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctrl = ref.read(visionControllerProvider.notifier);
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final t in ExerciseType.values)
                  ChoiceChip(
                    label: Text(t.label, style: const TextStyle(fontSize: 18)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    selected: state.exercise == t,
                    selectedColor: EggColors.vision.withValues(alpha: 0.3),
                    onSelected: (_) => ctrl.setExercise(t),
                  ),
              ],
            ),
            if (state.exercise != ExerciseType.none) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 110,
                    height: 110,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [EggColors.vision, EggColors.sky],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                            color: EggColors.vision.withValues(alpha: 0.4),
                            blurRadius: 16,
                            offset: const Offset(0, 6)),
                      ],
                    ),
                    child: Text('${state.reps}',
                        style: const TextStyle(
                            fontSize: 52, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Reps'), style: theme.textTheme.titleLarge),
                        const SizedBox(height: 4),
                        Text(
                          state.feedback ?? (state.running ? tr('Go when you\'re ready') : tr('Press Start')),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: state.lastRepGood
                                ? theme.colorScheme.onSurface
                                : EggColors.yolkDeep,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: ctrl.resetReps,
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: Text(tr('Reset count')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MoodCard extends ConsumerWidget {
  const _MoodCard({required this.state});
  final VisionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mood = state.mood;
    final (icon, color) = switch (mood?.mood) {
      MoodKind.happy => (Icons.sentiment_very_satisfied_rounded, EggColors.leaf),
      MoodKind.neutral => (Icons.sentiment_satisfied_rounded, EggColors.sky),
      MoodKind.sleepy => (Icons.bedtime_rounded, EggColors.lavender),
      MoodKind.low => (Icons.sentiment_dissatisfied_rounded, EggColors.coral),
      null => (Icons.face_rounded, theme.colorScheme.onSurfaceVariant),
    };
    final voiceOn = ref.watch(speechProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, size: 64, color: color),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mood?.mood.shownLabel ?? tr('Not sure yet'), style: theme.textTheme.titleLarge),
                      Text(
                        mood == null
                            ? tr('Look at the camera for a moment')
                            : tr('Confidence {n}%', {'n': (mood.confidence * 100).round()}),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.record_voice_over_rounded, size: 30),
              title: Text(tr('Talk to me'), style: const TextStyle(fontSize: 20)),
              subtitle: Text(tr('Count reps and give tips out loud')),
              value: voiceOn,
              onChanged: ref.read(speechProvider.notifier).setEnabled,
            ),
          ],
        ),
      ),
    );
  }
}

/// What "Face me" is doing, in words (null while it is off).
String? followStatusText(VisionState state, {required bool connected}) {
  if (!state.followOn) return null;
  if (!connected) return tr('Connect the robot first');
  if (!state.running) return tr('Start the camera to begin');
  return switch (state.follow?.status) {
    FollowStatus.turningLeft => tr('Turning left…'),
    FollowStatus.turningRight => tr('Turning right…'),
    FollowStatus.lost || null => tr('I can\'t see you, so I stay still'),
    FollowStatus.centred => tr('You are in the middle'),
  };
}

/// "Turn Face me on by itself" setting, shared by the Vision and Robot tabs.
class FollowAutoSwitch extends ConsumerWidget {
  const FollowAutoSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(visionControllerProvider.select((v) => v.followAuto));
    return SwitchListTile(
      key: const Key('follow-auto'),
      contentPadding: EdgeInsets.zero,
      title: Text(tr('Turn on Face me by itself when the robot camera turns on')),
      value: on,
      onChanged: ref.read(visionControllerProvider.notifier).setFollowAuto,
    );
  }
}

/// "Face me": the robot turns on the spot to keep the person in the middle
/// of the picture (one motor, so it turns but does not walk).
class _FollowCard extends ConsumerWidget {
  const _FollowCard({required this.state});
  final VisionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ctrl = ref.read(visionControllerProvider.notifier);
    final connected = ref.watch(robotControllerProvider.select((r) => r.connected));
    final status = followStatusText(state, connected: connected);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: const Key('follow-switch'),
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.center_focus_strong_rounded, size: 30),
              title: Text(tr('Face me'), style: const TextStyle(fontSize: 20)),
              subtitle: Text(tr('The robot turns to keep you in the middle of the picture')),
              value: state.followOn,
              onChanged: ctrl.setFollow,
            ),
            if (status != null) ...[
              const SizedBox(height: 6),
              Text(status, key: const Key('follow-status'), style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              FilledButton.icon(
                key: const Key('follow-stop'),
                style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
                onPressed: () => ctrl.setFollow(false),
                icon: const Icon(Icons.stop_rounded, size: 28),
                label: Text(tr('Stop')),
              ),
            ],
            SwitchListTile(
              key: const Key('follow-invert'),
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Turns the wrong way? Swap left and right')),
              value: state.followInvert,
              onChanged: ctrl.setFollowInvert,
            ),
            const FollowAutoSwitch(),
            Text(
              tr('Works best with the robot camera. The robot turns on the spot; it does not walk to you. Raise both arms to stop it.'),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _GestureCard extends ConsumerWidget {
  const _GestureCard({required this.state});
  final VisionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final connected = ref.watch(robotControllerProvider.select((r) => r.connected));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.back_hand_rounded, size: 30),
              title: Text(tr('Control robot with my arms'), style: const TextStyle(fontSize: 20)),
              subtitle: Text(connected ? tr('Robot connected') : tr('Connect the robot first')),
              value: state.gesturesOn,
              onChanged: ref.read(visionControllerProvider.notifier).setGestures,
            ),
            if (state.gesturesOn && state.gestureCandidate != null) ...[
              const SizedBox(height: 8),
              Text('${state.gestureCandidate!.poseText} → ${state.gestureCandidate!.actionText}',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: state.gestureProgress,
                  minHeight: 14,
                  color: EggColors.vision,
                ),
              ),
            ],
            if (state.lastGesture != null) ...[
              const SizedBox(height: 10),
              Text(tr('Last: {action}', {'action': state.lastGesture!.actionText}),
                  style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 12),
            for (final g in RobotGesture.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.circle, size: 10, color: EggColors.vision),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('${g.poseText} = ${g.actionText}',
                          style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
            Text(tr('Hold the pose for 1 second.'),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

class _SafetyNote extends StatelessWidget {
  const _SafetyNote();

  @override
  Widget build(BuildContext context) {
    return FeatureTile(
      icon: Icons.health_and_safety_rounded,
      color: EggColors.coral,
      title: tr('Fall watch is on'),
      subtitle: tr('While the camera runs, I ask "Are you okay?" if you fall. This is a test feature, not a medical alarm.'),
    );
  }
}

class _FallDialog extends StatelessWidget {
  const _FallDialog();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      backgroundColor: scheme.errorContainer,
      icon: Icon(Icons.warning_amber_rounded, size: 72, color: scheme.error),
      title: Text(tr('Are you okay?'),
          style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.w900, color: scheme.onErrorContainer)),
      content: Text(
        tr('It looks like you may have fallen.'),
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 22, color: scheme.onErrorContainer),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: EggColors.leaf,
              minimumSize: const Size(0, 76),
              textStyle: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
            ),
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.thumb_up_rounded, size: 34),
            label: Text(tr('I\'m OK')),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.onErrorContainer,
              side: BorderSide(color: scheme.onErrorContainer, width: 2),
              minimumSize: const Size(0, 64),
              textStyle:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('I need help')),
          ),
        ),
      ],
    );
  }
}
