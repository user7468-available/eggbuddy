import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets/decor.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../core/widgets/web_notice.dart';
import '../home/home_shell.dart';
import '../vision/vision_controller.dart';
import '../vision/vision_page.dart';
import 'ble_protocol.dart';
import 'fullscreen_kit.dart';
import 'mjpeg.dart';
import 'robot_controller.dart';

class RobotPage extends ConsumerWidget {
  const RobotPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final robot = ref.watch(robotControllerProvider);
    final (pillText, pillColor, pillIcon) = switch (robot.link) {
      RobotLink.connected => (tr('Connected'), EggColors.leaf, Icons.bluetooth_connected_rounded),
      RobotLink.connecting => (tr('Connecting…'), EggColors.yolkDeep, Icons.bluetooth_searching_rounded),
      RobotLink.disconnected => (tr('Not connected'), Colors.white, Icons.bluetooth_disabled_rounded),
    };

    return PageScaffold(
      title: tr('Robot'),
      header: GradientHeader(
        title: robot.connected ? (robot.deviceName ?? 'EggBuddy') : tr('My robot'),
        subtitle: robot.connected
            ? (robot.touched ? tr('That tickles!') : tr('Ready to roll'))
            : tr('Let\'s find your EggBuddy'),
        accent: EggColors.robot,
        mood: switch (robot.link) {
          RobotLink.connected => robot.touched ? EggMood.surprised : EggMood.happy,
          RobotLink.connecting => EggMood.neutral,
          RobotLink.disconnected => EggMood.offline,
        },
        trailing: StatusPill(
          label: pillText,
          color: robot.link == RobotLink.disconnected ? Colors.white : pillColor,
          icon: pillIcon,
        ),
      ),
      children: [
        if (kIsWeb) ...[
          WebOnlyNotice(
            text: tr('Web preview: driving the robot over Bluetooth and the robot camera work in the Android app. Here you can see how it looks.'),
          ),
          const SizedBox(height: 16),
        ],
        if (robot.message != null) ...[
          _MessageCard(
            text: robot.message!,
            showSettings: robot.permissionBlocked,
            onClose: ref.read(robotControllerProvider.notifier).clearMessage,
          ),
          const SizedBox(height: 16),
        ],
        if (!robot.connected) const _ConnectCard() else const _ConnectedCard(),
        const SizedBox(height: 22),
        SectionTitle(tr('Robot eyes'), color: EggColors.robot),
        const _RobotEyes(),
        const SizedBox(height: 22),
        SectionTitle(tr('Drive'), color: EggColors.robot),
        const _DriveCard(),
      ],
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.text,
    required this.onClose,
    this.showSettings = false,
  });
  final String text;
  final VoidCallback onClose;
  final bool showSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_rounded, color: scheme.onTertiaryContainer, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: scheme.onTertiaryContainer)),
              ),
              IconButton(
                tooltip: tr('Close'),
                onPressed: onClose,
                icon: Icon(Icons.close_rounded, color: scheme.onTertiaryContainer),
              ),
            ],
          ),
          if (showSettings)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton.tonalIcon(
                onPressed: AppPermissions.openSettings,
                icon: const Icon(Icons.settings_rounded),
                label: Text(tr('Open settings')),
              ),
            ),
        ],
      ),
    );
  }
}

class _ConnectCard extends ConsumerWidget {
  const _ConnectCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final robot = ref.watch(robotControllerProvider);
    final ctrl = ref.read(robotControllerProvider.notifier);
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: EggColors.robot),
              onPressed: kIsWeb || robot.link == RobotLink.connecting
                  ? null
                  : (robot.scanning ? ctrl.stopScan : ctrl.startScan),
              icon: robot.scanning
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 3, color: Colors.white))
                  : const Icon(Icons.radar_rounded, size: 30),
              label: Text(robot.scanning ? tr('Searching… tap to stop') : tr('Find my robot')),
            ),
            if (robot.link == RobotLink.connecting) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(minHeight: 8),
              const SizedBox(height: 8),
              Text(
                  robot.deviceName == null
                      ? tr('Connecting to robot…')
                      : tr('Connecting to {name}…', {'name': robot.deviceName}),
                  style: theme.textTheme.bodyLarge),
            ],
            if (robot.found.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(tr('Tap your robot:'), style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              for (final r in robot.found) ...[
                FeatureTile(
                  icon: Icons.egg_rounded,
                  color: EggColors.robot,
                  title: r.name,
                  subtitle: tr('Signal {bars}',
                      {'bars': '${'●' * r.bars}${'○' * (4 - r.bars)}'}),
                  onTap: () => ctrl.connect(r),
                ),
                const SizedBox(height: 10),
              ],
            ] else if (!robot.scanning && robot.link == RobotLink.disconnected) ...[
              const SizedBox(height: 14),
              Text(
                tr('Turn the robot on, keep it close, then tap "Find my robot".'),
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConnectedCard extends ConsumerWidget {
  const _ConnectedCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final robot = ref.watch(robotControllerProvider);
    final ctrl = ref.read(robotControllerProvider.notifier);
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: robot.touched
                    ? EggColors.rose.withValues(alpha: 0.25)
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Icon(
                    robot.touched ? Icons.favorite_rounded : Icons.touch_app_rounded,
                    size: 36,
                    color: robot.touched ? EggColors.rose : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      robot.touched
                          ? tr('Someone is patting me!')
                          : tr('Head pats today: {n}', {'n': robot.touchCount}),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => ctrl.send(RobotCommand.wiggle),
                    icon: const Icon(Icons.celebration_rounded),
                    label: Text(tr('Wiggle')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: ctrl.disconnect,
                    icon: const Icon(Icons.link_off_rounded),
                    label: Text(tr('Disconnect')),
                  ),
                ),
              ],
            ),
            if (robot.firmware != null && robot.firmware!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(tr('Firmware {version}', {'version': robot.firmware}),
                    style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton and "Face me" chip drawn over the robot camera while MediaPipe
/// is watching it (null otherwise).
Widget? robotEyeOverlay(VisionState v) {
  if (!v.running || v.source != VisionSource.robot) return null;
  return Stack(
    fit: StackFit.expand,
    children: [
      skeletonOverlay(v),
      if (v.followOn)
        Positioned(
          left: 12,
          bottom: 12,
          child: OverlayChip(
            key: const Key('eye-follow-chip'),
            color: const Color(0xCCF59E0B),
            child: Text(tr('Facing you'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ),
    ],
  );
}

/// Robot eyes with MediaPipe: the skeleton over the picture and "Face me",
/// which turns the robot to keep the person in the middle.
class _RobotEyes extends ConsumerWidget {
  const _RobotEyes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(visionControllerProvider);
    final vision = ref.read(visionControllerProvider.notifier);
    final connected = ref.watch(robotControllerProvider.select((r) => r.connected));
    final status = followStatusText(v, connected: connected);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CamCard(overlay: robotEyeOverlay(v)),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  key: const Key('robot-follow-switch'),
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.center_focus_strong_rounded, size: 30),
                  title: Text(tr('Face me'), style: const TextStyle(fontSize: 20)),
                  subtitle: Text(tr('The robot turns to keep you in the middle of the picture')),
                  value: v.followOn,
                  // MediaPipe runs only in the phone app.
                  onChanged: kIsWeb || v.starting ? null : vision.followFromRobotEye,
                ),
                if (status != null) ...[
                  Text(status,
                      key: const Key('robot-follow-status'),
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    key: const Key('robot-follow-stop'),
                    style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
                    onPressed: () => vision.setFollow(false),
                    icon: const Icon(Icons.stop_rounded, size: 28),
                    label: Text(tr('Stop')),
                  ),
                ],
                const FollowAutoSwitch(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Live ESP32-CAM view with play/stop and address editing. Reused by Vision.
class CamCard extends ConsumerWidget {
  const CamCard({super.key, this.overlay, this.onFullScreen, this.onReset});

  /// Optional painter layer drawn over the image (pose skeleton etc.).
  final Widget? overlay;

  /// Opens full screen. Defaults to the robot camera with movement buttons.
  final VoidCallback? onFullScreen;

  /// Restarts the camera. Defaults to reconnecting the Wi-Fi stream.
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cam = ref.watch(espCamProvider);
    final ctrl = ref.read(espCamProvider.notifier);
    final theme = Theme.of(context);
    final on = cam.status == CamStatus.live || cam.status == CamStatus.connecting;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Container(
              color: const Color(0xFF1E1B26),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (cam.frame != null && cam.status == CamStatus.live)
                    Image.memory(cam.frame!,
                        gaplessPlayback: true, fit: BoxFit.contain)
                  else
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            cam.status == CamStatus.error
                                ? Icons.videocam_off_rounded
                                : Icons.videocam_rounded,
                            size: 56,
                            color: Colors.white70,
                          ),
                          const SizedBox(height: 10),
                          if (cam.status == CamStatus.connecting)
                            const CircularProgressIndicator(color: Colors.white)
                          else
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Text(
                                cam.error ?? tr('Camera is off'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 18),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (overlay != null && cam.status == CamStatus.live) overlay!,
                  if (!kIsWeb)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: OverlayIconButton(
                        key: const Key('cam-fullscreen'),
                        icon: Icons.fullscreen_rounded,
                        tooltip: tr('Full screen'),
                        onPressed: onFullScreen ??
                            () => openFullScreen(
                                context, const RobotCamFullScreen()),
                      ),
                    ),
                  if (cam.status == CamStatus.live)
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(tr('LIVE  {fps} fps', {'fps': cam.fps.toStringAsFixed(0)}),
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 14)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: on ? theme.colorScheme.error : EggColors.robot),
                    // Web: an https page can't load the camera's plain-http stream.
                    onPressed: kIsWeb ? null : (on ? ctrl.stop : ctrl.start),
                    icon: Icon(on ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 30),
                    label: Text(on ? tr('Stop') : tr('Show camera')),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  key: const Key('cam-reset'),
                  iconSize: 30,
                  padding: const EdgeInsets.all(16),
                  tooltip: tr('Reset camera (turn off and on again)'),
                  onPressed: kIsWeb ? null : (onReset ?? ctrl.restart),
                  icon: const Icon(Icons.refresh_rounded),
                ),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  iconSize: 30,
                  padding: const EdgeInsets.all(16),
                  tooltip: tr('Camera address'),
                  onPressed: () => _editUrl(context, ref, cam.url),
                  icon: const Icon(Icons.edit_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editUrl(BuildContext context, WidgetRef ref, String current) async {
    final controller = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Camera address')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Shown on the ESP32-CAM serial monitor when it starts.')),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(
                hintText: 'http://192.168.1.50:81/stream',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: Text(tr('Save'))),
        ],
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      await ref.read(espCamProvider.notifier).setUrl(result);
    }
  }
}

/// Robot camera in full screen, turned sideways, with movement buttons on
/// top of the picture.
class RobotCamFullScreen extends ConsumerWidget {
  const RobotCamFullScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cam = ref.watch(espCamProvider);
    final ctrl = ref.read(espCamProvider.notifier);
    final v = ref.watch(visionControllerProvider);
    final overlay = robotEyeOverlay(v);
    final on = cam.status == CamStatus.live || cam.status == CamStatus.connecting;
    return CameraFullScreen(
      forceLandscape: true,
      picture: AspectRatio(
        aspectRatio: 4 / 3,
        child: cam.frame != null && cam.status == CamStatus.live
            ? Stack(fit: StackFit.expand, children: [
                Image.memory(cam.frame!, gaplessPlayback: true, fit: BoxFit.contain),
                ?overlay,
              ])
            : Center(
                child: cam.status == CamStatus.connecting
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(cam.error ?? tr('Camera is off'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 20)),
              ),
      ),
      status: [
        if (cam.status == CamStatus.live)
          OverlayChip(
            color: Colors.red,
            child: Text(tr('LIVE  {fps} fps', {'fps': cam.fps.toStringAsFixed(0)})),
          ),
      ],
      actions: [
        OverlayButton(
          icon: on ? Icons.stop_rounded : Icons.play_arrow_rounded,
          label: on ? tr('Stop') : tr('Show camera'),
          onPressed: on ? ctrl.stop : ctrl.start,
        ),
        OverlayButton(
          key: const Key('fs-reset'),
          icon: Icons.refresh_rounded,
          label: tr('Reset'),
          onPressed: ctrl.restart,
        ),
        FollowOverlayButton(state: v),
      ],
    );
  }
}

/// Full-screen "Face me" on/off button (robot camera only).
class FollowOverlayButton extends ConsumerWidget {
  const FollowOverlayButton({super.key, required this.state});
  final VisionState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vision = ref.read(visionControllerProvider.notifier);
    return OverlayButton(
      key: const Key('fs-follow-toggle'),
      icon: Icons.center_focus_strong_rounded,
      label: state.followOn ? tr('Stop Face me') : tr('Face me'),
      color: state.followOn ? const Color(0xFFF59E0B) : null,
      onPressed: kIsWeb || state.starting
          ? null
          : () => vision.followFromRobotEye(!state.followOn),
    );
  }
}

class _DriveCard extends ConsumerWidget {
  const _DriveCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final robot = ref.watch(robotControllerProvider);
    final ctrl = ref.read(robotControllerProvider.notifier);
    final theme = Theme.of(context);
    final enabled = robot.connected;

    Widget pad(DriveDirection d, IconData icon, String label, String semantics) =>
        _HoldButton(
          icon: icon,
          label: label,
          semantics: semantics,
          enabled: enabled,
          active: robot.driving == d,
          onStart: () => ctrl.startDrive(d),
          onStop: ctrl.stopDrive,
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            if (!enabled)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(tr('Connect the robot to drive.'),
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ),
            Text(tr('Hold an arrow to move. Let go to stop.'),
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            pad(DriveDirection.forward, Icons.arrow_upward_rounded, tr('Forward'),
                tr('Move Forward')),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                pad(DriveDirection.left, Icons.arrow_back_rounded, tr('Left'), tr('Move Left')),
                const SizedBox(width: 12),
                _StopButton(onPressed: enabled ? ctrl.stopDrive : null),
                const SizedBox(width: 12),
                pad(DriveDirection.right, Icons.arrow_forward_rounded, tr('Right'),
                    tr('Move Right')),
              ],
            ),
            const SizedBox(height: 12),
            pad(DriveDirection.backward, Icons.arrow_downward_rounded, tr('Back'),
                tr('Move Back')),
            const SizedBox(height: 20),
            Row(
              children: [
                const Icon(Icons.speed_rounded, size: 30),
                const SizedBox(width: 8),
                Text(tr('Speed'), style: theme.textTheme.titleMedium),
                Expanded(
                  child: Slider(
                    value: robot.speed.toDouble(),
                    min: 10,
                    max: 100,
                    divisions: 9,
                    label: '${robot.speed}',
                    onChanged: (v) => ctrl.setSpeed(v.round()),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text('${robot.speed}', style: theme.textTheme.titleMedium),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HoldButton extends StatelessWidget {
  const _HoldButton({
    required this.icon,
    required this.label,
    required this.semantics,
    required this.enabled,
    required this.active,
    required this.onStart,
    required this.onStop,
  });

  final IconData icon;
  final String label;

  /// Screen-reader name, e.g. "Move Forward".
  final String semantics;
  final bool enabled;
  final bool active;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? EggColors.robot : Theme.of(context).disabledColor;
    return Semantics(
      button: true,
      label: semantics,
      child: GestureDetector(
        onTapDown: enabled ? (_) => onStart() : null,
        onTapUp: enabled ? (_) => onStop() : null,
        onTapCancel: enabled ? onStop : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? color : color.withValues(alpha: 0.15),
            border: Border.all(color: color, width: 3),
            boxShadow: active
                ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 18)]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 44, color: active ? Colors.white : color),
              Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: active ? Colors.white : color)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StopButton extends StatelessWidget {
  const _StopButton({required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 96,
      height: 96,
      child: FilledButton(
        style: FilledButton.styleFrom(
          shape: const CircleBorder(),
          padding: EdgeInsets.zero,
          backgroundColor: scheme.error,
          foregroundColor: scheme.onError,
        ),
        onPressed: onPressed,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.stop_rounded, size: 44),
            Text(tr('STOP'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    );
  }
}
