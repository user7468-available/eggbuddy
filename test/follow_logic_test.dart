import 'package:egg_buddy/data/providers.dart';
import 'package:egg_buddy/features/robot/ble_protocol.dart';
import 'package:egg_buddy/features/robot/robot_controller.dart';
import 'package:egg_buddy/features/vision/vision_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:egg_buddy/features/vision/follow_logic.dart';
import 'package:egg_buddy/features/vision/pose_logic.dart';
import 'package:flutter_test/flutter_test.dart';

final _t0 = DateTime(2026, 12, 21, 10);

/// A standing person whose middle is at [x] (0 = left edge, 1 = right edge).
Body person(double x, {int ms = 0, double width = 0.12}) => Body({
      Lm.leftShoulder: Pt(x + width / 2, 0.30),
      Lm.rightShoulder: Pt(x - width / 2, 0.30),
      Lm.leftHip: Pt(x + width / 2 * 0.8, 0.55),
      Lm.rightHip: Pt(x - width / 2 * 0.8, 0.55),
    }, _t0.add(Duration(milliseconds: ms)));

void main() {
  test('person in the middle: the robot stays still', () {
    final f = PersonFollower();
    final s = f.update(person(0.55), _t0);
    expect(s.status, FollowStatus.centred);
    expect(s.turn, isNull);
  });

  test('person on the right of the picture: turn right, faster when farther', () {
    final near = PersonFollower(smoothing: 1).update(person(0.70), _t0);
    final far = PersonFollower(smoothing: 1).update(person(0.95), _t0);
    expect(near.turn, DriveDirection.right);
    expect(near.status, FollowStatus.turningRight);
    expect(far.turn, DriveDirection.right);
    expect(far.speed, greaterThan(near.speed));
    expect(far.speed, lessThanOrEqualTo(35));
    expect(near.speed, greaterThanOrEqualTo(20));
  });

  test('person on the left: turn left; Swap left and right turns the other way', () {
    expect(PersonFollower(smoothing: 1).update(person(0.2), _t0).turn, DriveDirection.left);
    final swapped = PersonFollower(smoothing: 1).update(person(0.2), _t0, invert: true);
    expect(swapped.turn, DriveDirection.right);
    expect(swapped.status, FollowStatus.turningRight);
  });

  test('hysteresis: keeps turning until well inside the middle, then stops', () {
    final f = PersonFollower(smoothing: 1);
    expect(f.update(person(0.80), _t0).turn, DriveDirection.right);
    // 0.60 is inside the start band (0.15) but not the stop band (0.07).
    expect(f.update(person(0.60), _t0).turn, DriveDirection.right);
    expect(f.update(person(0.55), _t0).turn, isNull);
    // Once still, 0.60 is not enough to start again.
    expect(f.update(person(0.60), _t0).turn, isNull);
  });

  test('smoothing: one jumpy frame does not swing the robot', () {
    final f = PersonFollower();
    f.update(person(0.5), _t0);
    final s = f.update(person(0.75), _t0.add(const Duration(milliseconds: 200)));
    expect(s.x, closeTo(0.625, 0.001));
    expect(s.turn, isNull);
  });

  test('nobody seen: never turns, and after 1 s says it lost the person', () {
    final f = PersonFollower(smoothing: 1);
    expect(f.update(person(0.9), _t0).turn, DriveDirection.right);
    final miss = f.update(null, _t0.add(const Duration(milliseconds: 300)));
    expect(miss.turn, isNull);
    expect(miss.status, isNot(FollowStatus.lost));
    final lost = f.update(null, _t0.add(const Duration(milliseconds: 1100)));
    expect(lost.turn, isNull);
    expect(lost.status, FollowStatus.lost);
    expect(lost.x, isNull);
  });

  test('only hips or only shoulders seen still works', () {
    final hipsOnly = Body({Lm.leftHip: const Pt(0.88, 0.6), Lm.rightHip: const Pt(0.8, 0.6)}, _t0);
    expect(PersonFollower(smoothing: 1).update(hipsOnly, _t0).turn, DriveDirection.right);
    final faceOnly = Body({Lm.nose: const Pt(0.9, 0.2)}, _t0);
    expect(PersonFollower().update(faceOnly, _t0).status, FollowStatus.lost);
  });

  group('Vision tab wiring', () {
    late ProviderContainer c;
    late _FakeRobot robot;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
      SharedPreferences.setMockInitialValues({'voice_on': false});
      final prefs = await SharedPreferences.getInstance();
      robot = _FakeRobot();
      c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        robotControllerProvider.overrideWith(() => robot),
      ]);
    });
    tearDown(() => c.dispose());

    test('Face me turns the robot towards the person, one pulse per frame', () {
      final v = c.read(visionControllerProvider.notifier);
      v.debugHandleBody(person(0.9));
      expect(robot.calls, isEmpty, reason: 'off by default');
      v.setFollow(true);
      v.debugHandleBody(person(0.9));
      expect(robot.calls.last, startsWith('pulse R:'));
      expect(c.read(visionControllerProvider).follow?.status, FollowStatus.turningRight);
      v.setFollowInvert(true);
      v.debugHandleBody(person(0.9, ms: 200));
      expect(robot.calls.last, startsWith('pulse L:'));
    });

    test('both arms up, the Stop path and stopping the camera all turn it off', () {
      final v = c.read(visionControllerProvider.notifier);
      v.setFollow(true);
      // Both wrists above the head, held for over a second.
      Body armsUp(int ms) => Body({
            Lm.nose: const Pt(0.5, 0.25),
            Lm.leftShoulder: const Pt(0.56, 0.35),
            Lm.rightShoulder: const Pt(0.44, 0.35),
            Lm.leftWrist: const Pt(0.58, 0.1),
            Lm.rightWrist: const Pt(0.42, 0.1),
            Lm.leftHip: const Pt(0.55, 0.6),
            Lm.rightHip: const Pt(0.45, 0.6),
          }, _t0.add(Duration(milliseconds: ms)));
      v.debugHandleBody(armsUp(0));
      v.debugHandleBody(armsUp(600));
      expect(c.read(visionControllerProvider).followOn, isTrue);
      v.debugHandleBody(armsUp(1200));
      expect(c.read(visionControllerProvider).followOn, isFalse);
      expect(robot.calls.last, 'stopDrive');

      v.setFollow(true);
      v.stop();
      expect(c.read(visionControllerProvider).followOn, isFalse);
      expect(robot.calls.last, 'stopPulse');
    });

    test('Swap left and right is remembered', () async {
      c.read(visionControllerProvider.notifier).setFollowInvert(true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('follow_invert'), isTrue);
    });
  });
}

class _FakeRobot extends RobotController {
  final calls = <String>[];

  @override
  RobotState build() => const RobotState();

  @override
  void pulse(DriveDirection dir, int speed, {Duration length = const Duration(milliseconds: 300)}) =>
      calls.add('pulse ${DriveCommand(dir, speed).encode()}');

  @override
  Future<void> stopPulse() async => calls.add('stopPulse');

  @override
  Future<void> stopDrive() async => calls.add('stopDrive');
}
