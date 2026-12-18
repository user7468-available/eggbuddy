import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/orientation_lock.dart';
import '../../core/theme.dart';
import 'ble_protocol.dart';
import 'robot_controller.dart';

/// Full-screen camera frame shared by the robot camera and Vision.
///
/// The picture sits in the middle on the EggBuddy night background. Small
/// see-through buttons sit in the empty bands around it: close (top right),
/// status chips (top left), actions (left side when sideways, bottom when
/// upright) and, for the robot cameras, the movement buttons on the right.
/// Tapping the picture hides or shows the buttons, and they fade by
/// themselves after [hideAfter] without a touch.
class CameraFullScreen extends StatefulWidget {
  const CameraFullScreen({
    super.key,
    required this.picture,
    this.status = const [],
    this.actions = const [],
    this.forceLandscape = false,
    this.drive = true,
  });

  /// The camera image (with any overlay), centred and letter-boxed.
  final Widget picture;

  /// Small read-only chips in the top-left corner (LIVE, rep count…).
  final List<Widget> status;

  /// Round [OverlayButton]s: Stop, Reset, Flip camera…
  final List<Widget> actions;

  /// Turn the screen sideways while open (robot cameras).
  final bool forceLandscape;

  /// Show the robot's movement buttons (sideways only). Off for the phone
  /// camera, which is not on the robot.
  final bool drive;

  /// Buttons fade after this long without a touch.
  static const hideAfter = Duration(seconds: 4);

  @override
  State<CameraFullScreen> createState() => _CameraFullScreenState();
}

class _CameraFullScreenState extends State<CameraFullScreen> {
  bool _controls = true;
  Timer? _hideTimer;
  int _fingers = 0;

  void _armHide() {
    _hideTimer?.cancel();
    // Never fade while a finger is down (holding a drive arrow).
    if (!_controls || _fingers > 0) return;
    _hideTimer = Timer(CameraFullScreen.hideAfter, () {
      if (mounted && _fingers == 0) setState(() => _controls = false);
    });
  }

  void _toggle() {
    setState(() => _controls = !_controls);
    _armHide();
  }

  @override
  void initState() {
    super.initState();
    if (widget.forceLandscape) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _armHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    // Back to the app's normal rule and visible system bars.
    AppOrientation.apply();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final drive = widget.drive && landscape;
    const gap = SizedBox(width: 10, height: 10);

    Widget controls(Widget child) => IgnorePointer(
          ignoring: !_controls,
          child: AnimatedOpacity(
            opacity: _controls ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: child,
          ),
        );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _Night.base,
        body: Listener(
          // Any touch keeps the buttons up; the timer restarts on release.
          onPointerDown: (_) {
            _fingers++;
            _hideTimer?.cancel();
          },
          onPointerUp: (_) {
            _fingers = (_fingers - 1).clamp(0, 10);
            _armHide();
          },
          onPointerCancel: (_) {
            _fingers = (_fingers - 1).clamp(0, 10);
            _armHide();
          },
          child: Stack(
            children: [
              const Positioned.fill(child: NightBackdrop()),
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('fs-picture'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggle,
                  child: Center(child: widget.picture),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        right: 64,
                        child: controls(Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.status,
                        )),
                      ),
                      // Close stays visible even when the buttons are hidden.
                      Positioned(
                        right: 0,
                        top: 0,
                        child: OverlayButton(
                          key: const Key('exit-fullscreen'),
                          icon: Icons.close_rounded,
                          label: tr('Leave full screen'),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                      if (landscape)
                        Positioned(
                          left: 0,
                          top: 56,
                          bottom: 0,
                          child: controls(Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final a in widget.actions) ...[a, gap],
                            ],
                          )),
                        )
                      else
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: controls(Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final (i, a) in widget.actions.indexed) ...[
                                    if (i > 0) gap,
                                    a,
                                  ],
                                ],
                              ),
                              if (widget.drive) ...[
                                gap,
                                OverlayChip(
                                  key: const Key('turn-to-drive'),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.screen_rotation_rounded),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(tr('Turn sideways to drive')),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          )),
                        ),
                      if (drive)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: controls(const Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              SpeedChip(),
                              SizedBox(height: 8),
                              DrivePad(),
                            ],
                          )),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The EggBuddy night colours behind the full-screen picture.
abstract final class _Night {
  static const base = Color(0xFF1B1C38);
  static const top = Color(0xFF1E2140);
  static const mid = Color(0xFF2B1F45);
  static const bottom = Color(0xFF14162B);
}

/// Navy-to-purple gradient with a soft egg-yolk glow at the bottom and a
/// faint dot pattern, so the bands around the picture are not plain black.
class NightBackdrop extends StatelessWidget {
  const NightBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      key: Key('fs-backdrop'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-0.6, -1),
          end: Alignment(0.6, 1),
          colors: [_Night.top, _Night.mid, _Night.bottom],
          stops: [0, 0.55, 1],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, 1.4),
            radius: 0.9,
            colors: [Color(0x55FFB84A), Color(0x00FFB84A)],
          ),
        ),
        child: CustomPaint(painter: _DotsPainter(), size: Size.infinite),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x12FFFFFF);
    const step = 18.0;
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter oldDelegate) => false;
}

/// Opens [page] as a full-screen route (no slide animation, feels instant).
Future<void> openFullScreen(BuildContext context, Widget page) {
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (_, _, _) => page,
    transitionsBuilder: (_, anim, _, child) =>
        FadeTransition(opacity: anim, child: child),
  ));
}

/// Dark see-through chip for status text on top of the picture.
class OverlayChip extends StatelessWidget {
  const OverlayChip({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color ?? Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
            color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
        child: IconTheme(
          data: const IconThemeData(color: Colors.white, size: 15),
          child: child,
        ),
      ),
    );
  }
}

/// Small round see-through button on top of the picture. The label is not
/// drawn (it would cover the picture) but is the tooltip and the
/// screen-reader name.
class OverlayButton extends StatelessWidget {
  const OverlayButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  static const double size = 38;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fill = color != null && enabled
        ? color!.withValues(alpha: 0.85)
        : Colors.white.withValues(alpha: 0.14);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: fill,
          shape: CircleBorder(
            side: BorderSide(
              color: color != null && enabled
                  ? color!
                  : Colors.white.withValues(alpha: enabled ? 0.3 : 0.15),
              width: 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon,
                  size: 19,
                  color: Colors.white.withValues(alpha: enabled ? 1 : 0.35)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Square icon button used for "full screen" and "close" on top of pictures.
class OverlayIconButton extends StatelessWidget {
  const OverlayIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Colors.white, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, color: Colors.white, size: 26),
          ),
        ),
      ),
    );
  }
}

/// Speed slider in a dark chip.
class SpeedChip extends ConsumerWidget {
  const SpeedChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speed = ref.watch(robotControllerProvider.select((r) => r.speed));
    final ctrl = ref.read(robotControllerProvider.notifier);
    return OverlayChip(
      child: SizedBox(
        width: 116,
        child: Row(
          children: [
            Semantics(label: tr('Speed'), child: Text('$speed')),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: EggColors.robot,
                  thumbColor: Colors.white,
                  inactiveTrackColor: Colors.white24,
                ),
                child: Slider(
                  value: speed.toDouble(),
                  min: 10,
                  max: 100,
                  divisions: 9,
                  onChanged: (v) => ctrl.setSpeed(v.round()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// See-through movement buttons that float on top of the camera picture.
/// Hold an arrow to move, let go to stop, same as the Drive card.
class DrivePad extends ConsumerWidget {
  const DrivePad({super.key});

  static const double _size = 36;
  static const double _gap = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final robot = ref.watch(robotControllerProvider);
    final ctrl = ref.read(robotControllerProvider.notifier);
    final enabled = robot.connected;

    Widget arrow(DriveDirection d, IconData icon, String id, String label) =>
        _PadButton(
          icon: icon,
          id: id,
          label: label,
          enabled: enabled,
          active: robot.driving == d,
          onStart: () => ctrl.startDrive(d),
          onStop: ctrl.stopDrive,
        );

    const gap = SizedBox(width: _gap, height: _gap);
    const empty = SizedBox(width: _size, height: _size);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!enabled)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(tr('Robot not connected'),
                style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          empty,
          gap,
          arrow(DriveDirection.forward, Icons.arrow_upward_rounded, 'forward',
              tr('Move Forward')),
          gap,
          empty,
        ]),
        gap,
        Row(mainAxisSize: MainAxisSize.min, children: [
          arrow(DriveDirection.left, Icons.arrow_back_rounded, 'left', tr('Move Left')),
          gap,
          _PadStop(onPressed: enabled ? ctrl.stopDrive : null),
          gap,
          arrow(DriveDirection.right, Icons.arrow_forward_rounded, 'right',
              tr('Move Right')),
        ]),
        gap,
        Row(mainAxisSize: MainAxisSize.min, children: [
          empty,
          gap,
          arrow(DriveDirection.backward, Icons.arrow_downward_rounded, 'back',
              tr('Move Back')),
          gap,
          empty,
        ]),
      ],
    );
  }
}

class _PadButton extends StatelessWidget {
  const _PadButton({
    required this.icon,
    required this.id,
    required this.label,
    required this.enabled,
    required this.active,
    required this.onStart,
    required this.onStop,
  });

  final IconData icon;

  /// Fixed English id for the widget key ('forward', 'back'…).
  final String id;

  /// Screen-reader name, e.g. "Move Forward".
  final String label;
  final bool enabled;
  final bool active;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? EggColors.robot : Colors.grey;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        onTapDown: enabled ? (_) => onStart() : null,
        onTapUp: enabled ? (_) => onStop() : null,
        onTapCancel: enabled ? onStop : null,
        child: AnimatedContainer(
          key: Key('pad-$id'),
          duration: const Duration(milliseconds: 120),
          width: DrivePad._size,
          height: DrivePad._size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: active
                ? color.withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.12),
            border: Border.all(
                color: active ? color : Colors.white.withValues(alpha: 0.28)),
          ),
          child: Icon(icon,
              size: 20,
              color: Colors.white.withValues(alpha: enabled ? 1 : 0.45)),
        ),
      ),
    );
  }
}

class _PadStop extends StatelessWidget {
  const _PadStop({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tr('Stop the robot'),
      child: Material(
        color: enabled
            ? const Color(0xFFE53935).withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
              color: enabled
                  ? const Color(0xFFE53935)
                  : Colors.white.withValues(alpha: 0.2)),
        ),
        child: InkWell(
          key: const Key('pad-stop'),
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: SizedBox(
            width: DrivePad._size,
            height: DrivePad._size,
            child: Center(
              child: Text(tr('STOP'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: enabled ? 1 : 0.45),
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  )),
            ),
          ),
        ),
      ),
    );
  }
}
