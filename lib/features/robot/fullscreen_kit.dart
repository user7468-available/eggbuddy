import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'ble_protocol.dart';
import 'robot_controller.dart';

/// Full-screen camera frame shared by the robot camera and Vision.
///
/// The picture fills the screen; on top float a close button, status chips
/// (top left), action chips (bottom left) and the robot's movement buttons
/// (bottom right), so the robot can be driven while watching.
class CameraFullScreen extends StatefulWidget {
  const CameraFullScreen({
    super.key,
    required this.picture,
    this.status = const [],
    this.actions = const [],
    this.forceLandscape = false,
  });

  /// The camera image (with any overlay), centred and letter-boxed.
  final Widget picture;

  /// Small read-only chips in the top-left corner (LIVE, rep count…).
  final List<Widget> status;

  /// Buttons in the bottom-left corner (Reset, Stop, Flip camera…).
  final List<Widget> actions;

  /// Turn the screen sideways while open. Used for the robot camera; the
  /// phone camera follows however the phone is held.
  final bool forceLandscape;

  @override
  State<CameraFullScreen> createState() => _CameraFullScreenState();
}

class _CameraFullScreenState extends State<CameraFullScreen> {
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
  }

  @override
  void dispose() {
    // Back to the app's normal behaviour: any orientation, bars visible.
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // Upright: picture near the top so the movement buttons below
            // cover as little of it as possible.
            Positioned.fill(
              child: landscape
                  ? Center(child: widget.picture)
                  : SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 140),
                        child: Align(
                            alignment: Alignment.topCenter,
                            child: widget.picture),
                      ),
                    ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      right: 72,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ...widget.status,
                          // In portrait the actions sit up here, so the
                          // movement buttons get the bottom of the screen.
                          if (!landscape) ...widget.actions,
                        ],
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: OverlayIconButton(
                        key: const Key('exit-fullscreen'),
                        icon: Icons.close_rounded,
                        tooltip: 'Leave full screen',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    if (landscape)
                      Positioned(
                        left: 0,
                        bottom: 0,
                        right: 280,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          children: [...widget.actions, const SpeedChip()],
                        ),
                      ),
                    if (landscape)
                      const Positioned(right: 0, bottom: 0, child: DrivePad())
                    else
                      const Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SpeedChip(),
                            SizedBox(height: 10),
                            DrivePad(),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color ?? Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
            color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
        child: IconTheme(
          data: const IconThemeData(color: Colors.white, size: 22),
          child: child,
        ),
      ),
    );
  }
}

/// Dark see-through button with an icon and a label, for the bottom-left
/// actions on top of the picture.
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

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Material(
      color: (color ?? Colors.black).withValues(alpha: color == null ? 0.55 : 0.85),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  color: Colors.white.withValues(alpha: enabled ? 1 : 0.4),
                  size: 26),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: enabled ? 1 : 0.4),
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  )),
            ],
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
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Colors.white, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Icon(icon, color: Colors.white, size: 30),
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
        width: 230,
        child: Row(
          children: [
            const Icon(Icons.speed_rounded),
            const SizedBox(width: 6),
            Text('$speed'),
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

  static const double _size = 74;
  static const double _gap = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final robot = ref.watch(robotControllerProvider);
    final ctrl = ref.read(robotControllerProvider.notifier);
    final enabled = robot.connected;

    Widget arrow(DriveDirection d, IconData icon, String label) =>
        _PadButton(
          icon: icon,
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
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: OverlayChip(child: Text('Robot not connected')),
          ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          empty,
          gap,
          arrow(DriveDirection.forward, Icons.arrow_upward_rounded, 'Forward'),
          gap,
          empty,
        ]),
        gap,
        Row(mainAxisSize: MainAxisSize.min, children: [
          arrow(DriveDirection.left, Icons.arrow_back_rounded, 'Left'),
          gap,
          _PadStop(onPressed: enabled ? ctrl.stopDrive : null),
          gap,
          arrow(DriveDirection.right, Icons.arrow_forward_rounded, 'Right'),
        ]),
        gap,
        Row(mainAxisSize: MainAxisSize.min, children: [
          empty,
          gap,
          arrow(DriveDirection.backward, Icons.arrow_downward_rounded, 'Back'),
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
    required this.label,
    required this.enabled,
    required this.active,
    required this.onStart,
    required this.onStop,
  });

  final IconData icon;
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
      label: 'Move $label',
      child: GestureDetector(
        onTapDown: enabled ? (_) => onStart() : null,
        onTapUp: enabled ? (_) => onStop() : null,
        onTapCancel: enabled ? onStop : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: DrivePad._size,
          height: DrivePad._size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? color.withValues(alpha: 0.95)
                : Colors.black.withValues(alpha: 0.35),
            border: Border.all(color: color, width: 3),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 34,
                  color: Colors.white.withValues(alpha: enabled ? 1 : 0.45)),
              Text(label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white.withValues(alpha: enabled ? 1 : 0.45),
                  )),
            ],
          ),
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
      label: 'Stop the robot',
      child: Material(
        color: enabled
            ? const Color(0xFFE53935).withValues(alpha: 0.9)
            : Colors.black.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
              color: enabled ? const Color(0xFFE53935) : Colors.grey, width: 3),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onPressed,
          child: SizedBox(
            width: DrivePad._size,
            height: DrivePad._size,
            child: Center(
              child: Text('STOP',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: enabled ? 1 : 0.45),
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  )),
            ),
          ),
        ),
      ),
    );
  }
}
