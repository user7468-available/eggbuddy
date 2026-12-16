import 'package:egg_buddy/features/vision/pose_logic.dart';
import 'package:flutter_test/flutter_test.dart';

final t0 = DateTime(2026, 12, 1, 9);

/// Standing person facing the camera. [kneeBend] 0 = straight legs,
/// 1 = deep squat. Coordinates normalised, person's left on image right.
Body standing({
  double kneeBend = 0,
  int ms = 0,
  double armAngle = 0, // 0 = down, 180 = overhead
  double tilt = 0,
  double hipY = 0.55,
}) {
  final t = t0.add(Duration(milliseconds: ms));
  final hipShift = kneeBend * 0.12;
  final hy = hipY + hipShift;
  final sy = hy - 0.25;
  final kneeX = kneeBend * 0.12;
  Pt arm(double sx, double sign) {
    // Rotate the arm about the shoulder: 0° hangs down, 180° points up.
    final a = armAngle * 3.14159265 / 180;
    return Pt(sx + sign * 0.18 * _sin(a), sy + 0.18 * _cos(a));
  }

  return Body({
    Lm.nose: Pt(0.5 + tilt, sy - 0.1),
    Lm.leftShoulder: Pt(0.58 + tilt, sy),
    Lm.rightShoulder: Pt(0.42 + tilt, sy),
    Lm.leftElbow: arm(0.58 + tilt, 1),
    Lm.rightElbow: arm(0.42 + tilt, -1),
    Lm.leftWrist: _ext(arm(0.58 + tilt, 1), 0.58 + tilt, sy),
    Lm.rightWrist: _ext(arm(0.42 + tilt, -1), 0.42 + tilt, sy),
    Lm.leftHip: Pt(0.55, hy),
    Lm.rightHip: Pt(0.45, hy),
    Lm.leftKnee: Pt(0.55 + kneeX, hy + 0.18 - kneeBend * 0.08),
    Lm.rightKnee: Pt(0.45 + kneeX, hy + 0.18 - kneeBend * 0.08),
    Lm.leftAnkle: const Pt(0.55, 0.95),
    Lm.rightAnkle: const Pt(0.45, 0.95),
  }, t);
}

double _sin(double a) => _taylorSin(a);
double _cos(double a) => _taylorSin(a + 3.14159265 / 2);
double _taylorSin(double x) {
  // good enough on 0..2π for tests
  while (x > 3.14159265) {
    x -= 2 * 3.14159265;
  }
  var term = x, sum = x;
  for (var n = 1; n < 10; n++) {
    term *= -x * x / ((2 * n) * (2 * n + 1));
    sum += term;
  }
  return sum;
}

/// Wrist continues straight past the elbow.
Pt _ext(Pt elbow, double sx, double sy) =>
    Pt(elbow.x + (elbow.x - sx), elbow.y + (elbow.y - sy));

void main() {
  test('angleDeg', () {
    expect(angleDeg(const Pt(0, 0), const Pt(1, 0), const Pt(1, 1)), closeTo(90, 0.01));
    expect(angleDeg(const Pt(0, 0), const Pt(1, 0), const Pt(2, 0)), closeTo(180, 0.01));
  });

  test('squat counter counts full reps and ignores shallow ones', () {
    final c = SquatCounter();
    var ms = 0;
    void cycle(double depth) {
      for (final b in [0.0, 0.4, depth, depth, 0.4, 0.0, 0.0]) {
        c.update(standing(kneeBend: b, ms: ms += 100));
      }
    }

    cycle(1.0);
    cycle(1.0);
    expect(c.reps, 2);
    cycle(0.35); // shallow
    expect(c.reps, 2);
  });

  test('arm raise counter', () {
    final c = ArmRaiseCounter();
    var ms = 0;
    for (var i = 0; i < 3; i++) {
      for (final a in [0.0, 90.0, 170.0, 170.0, 90.0, 10.0]) {
        c.update(standing(armAngle: a, ms: ms += 100));
      }
    }
    expect(c.reps, 3);
  });

  test('gesture classify', () {
    expect(GestureRecognizer.classify(standing(armAngle: 180)), RobotGesture.stop);
    expect(GestureRecognizer.classify(standing(armAngle: 90)), RobotGesture.wiggle);
    expect(GestureRecognizer.classify(standing()), isNull);
  });

  test('gesture must be held before firing', () {
    final g = GestureRecognizer();
    expect(g.update(standing(armAngle: 180, ms: 0)).fired, isNull);
    expect(g.update(standing(armAngle: 180, ms: 500)).fired, isNull);
    expect(g.update(standing(armAngle: 180, ms: 1100)).fired, RobotGesture.stop);
    // cooldown
    expect(g.update(standing(armAngle: 180, ms: 2200)).fired, isNull);
  });

  test('fall detector: sudden drop then lying', () {
    final f = FallDetector();
    FallResult? r;
    var ms = 0;
    for (var i = 0; i < 5; i++) {
      r ??= f.update(standing(ms: ms += 100));
    }
    // falls: hips drop to the floor and the body tips over
    for (var i = 0; i < 25; i++) {
      r ??= f.update(standing(ms: ms += 100, hipY: 0.88, tilt: 0.3));
    }
    expect(r, isNotNull);
    expect(r!.confidence, greaterThan(0.5));
  });

  test('fall detector: normal standing does not alarm', () {
    final f = FallDetector();
    for (var i = 0; i < 100; i++) {
      expect(f.update(standing(ms: i * 100)), isNull);
    }
  });

  test('fall detector: something already lying (never stood) does not alarm',
      () {
    // e.g. a pile of clothes on a bed that looks like a lying body
    final f = FallDetector();
    for (var i = 0; i < 120; i++) {
      expect(f.update(standing(ms: i * 100, hipY: 0.88, tilt: 0.7)), isNull);
    }
  });

  test('fall detector: after "I\'m OK" it waits until they stand again', () {
    final f = FallDetector(cooldown: Duration.zero);
    FallResult? r;
    var ms = 0;
    for (var i = 0; i < 5; i++) {
      r ??= f.update(standing(ms: ms += 100));
    }
    for (var i = 0; i < 60; i++) {
      r ??= f.update(standing(ms: ms += 100, hipY: 0.88, tilt: 0.7));
    }
    expect(r, isNotNull);
    f.reset(); // user answered
    for (var i = 0; i < 80; i++) {
      expect(f.update(standing(ms: ms += 100, hipY: 0.88, tilt: 0.7)), isNull);
    }
  });

  test('mood estimator', () {
    final m = MoodEstimator();
    MoodReading? r;
    for (var i = 0; i < 5; i++) {
      r = m.update(FaceSample(
          time: t0.add(Duration(milliseconds: i * 300)),
          smile: 0.9, leftEyeOpen: 0.9, rightEyeOpen: 0.9));
    }
    expect(r!.mood, MoodKind.happy);

    final s = MoodEstimator();
    for (var i = 0; i < 5; i++) {
      r = s.update(FaceSample(
          time: t0.add(Duration(milliseconds: i * 300)),
          smile: 0.05, leftEyeOpen: 0.05, rightEyeOpen: 0.1));
    }
    expect(r!.mood, MoodKind.sleepy);
  });

  test('jpegSize reads SOF0', () {
    final bytes = [
      0xFF, 0xD8, // SOI
      0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, // APP0 len 4
      0xFF, 0xC0, 0x00, 0x11, 0x08, 0x01, 0xE0, 0x02, 0x80, // SOF0 480x640
      0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    ];
    expect(jpegSize(bytes), (640, 480));
  });

  group('phone camera frames', () {
    test('iOS frames are already upright, so no rotation and no extra mirror', () {
      for (final front in [true, false]) {
        for (final dev in [0, 90, 180, 270]) {
          expect(
            cameraFrameRotation(
                ios: true, sensorOrientation: 90, deviceOrientationDeg: dev, frontCamera: front),
            0,
          );
        }
      }
      expect(mirrorPhoneSkeleton(ios: true, frontCamera: true), isFalse);
    });

    test('Android combines sensor and device angles and mirrors the front camera', () {
      expect(
          cameraFrameRotation(
              ios: false, sensorOrientation: 270, deviceOrientationDeg: 0, frontCamera: true),
          270);
      expect(
          cameraFrameRotation(
              ios: false, sensorOrientation: 90, deviceOrientationDeg: 0, frontCamera: false),
          90);
      expect(
          cameraFrameRotation(
              ios: false, sensorOrientation: 90, deviceOrientationDeg: 90, frontCamera: false),
          0);
      expect(mirrorPhoneSkeleton(ios: false, frontCamera: true), isTrue);
      expect(mirrorPhoneSkeleton(ios: false, frontCamera: false), isFalse);
    });
  });

  group('full-body skeleton', () {
    test('connections match MediaPipe Pose and stay inside the 33 landmarks', () {
      expect(poseConnections, hasLength(35));
      for (final (a, b) in poseConnections) {
        expect(a, inInclusiveRange(0, poseLandmarkCount - 1));
        expect(b, inInclusiveRange(0, poseLandmarkCount - 1));
      }
      // every landmark is used by at least one line
      final used = {for (final (a, b) in poseConnections) ...[a, b]};
      expect(used, hasLength(poseLandmarkCount));
      expect(isFaceConnection((0, 1)), isTrue);
      expect(isFaceConnection((11, 12)), isFalse);
    });

    test('Body keeps all landmarks when given', () {
      final all = List.generate(poseLandmarkCount, (i) => Pt(i / 33, 0.5));
      final b = Body(const {}, DateTime(2026), all);
      expect(b.all, hasLength(33));
      expect(Body(const {}, DateTime(2026)).all, isEmpty);
    });
  });

  group('MediaPipe mapping', () {
    test('body uses MediaPipe pose indices for the logic points', () {
      final all = List.generate(poseLandmarkCount, (i) => Pt(i / 100, 0.5, 0.9));
      final b = bodyFromPoseLandmarks(all, DateTime(2026));
      expect(b[Lm.nose]!.x, closeTo(0.00, 1e-9));
      expect(b[Lm.leftShoulder]!.x, closeTo(0.11, 1e-9));
      expect(b[Lm.rightWrist]!.x, closeTo(0.16, 1e-9));
      expect(b[Lm.leftHip]!.x, closeTo(0.23, 1e-9));
      expect(b[Lm.rightAnkle]!.x, closeTo(0.28, 1e-9));
      expect(b.all, hasLength(33));
    });

    test('hand connections cover all 21 points with 21 bones', () {
      expect(handConnections, hasLength(21));
      final used = {for (final (a, b) in handConnections) ...[a, b]};
      expect(used, hasLength(handLandmarkCount));
      expect(used.every((i) => i >= 0 && i < handLandmarkCount), isTrue);
    });

    test('face contour lines stay inside the 478 points and close the oval', () {
      for (final (a, b) in faceContourConnections) {
        expect(a, inInclusiveRange(0, faceLandmarkCount - 1));
        expect(b, inInclusiveRange(0, faceLandmarkCount - 1));
      }
      expect(faceContourConnections.first, (10, 338));
      expect(faceContourConnections.contains((109, 10)), isTrue);
    });

    test('mood inputs come from blendshapes', () {
      final s = faceSampleFromMediaPipe(
        time: DateTime(2026),
        blendshapes: const {
          'mouthSmileLeft': 0.8,
          'mouthSmileRight': 0.6,
          'eyeBlinkLeft': 0.1,
          'eyeBlinkRight': 0.3,
        },
      );
      expect(s.smile, closeTo(0.7, 1e-9));
      expect(s.leftEyeOpen, closeTo(0.9, 1e-9));
      expect(s.rightEyeOpen, closeTo(0.7, 1e-9));
      expect(s.headPitch, isNull);
    });

    test('head pitch: level face ~0, head down is negative', () {
      final level = faceSampleFromMediaPipe(
          time: DateTime(2026), blendshapes: const {},
          foreheadY: 0.3, foreheadZ: 0, chinY: 0.6, chinZ: 0);
      expect(level.headPitch!, closeTo(0, 1e-9));
      final down = faceSampleFromMediaPipe(
          time: DateTime(2026), blendshapes: const {},
          foreheadY: 0.3, foreheadZ: -0.05, chinY: 0.55, chinZ: 0.1);
      expect(down.headPitch!, lessThan(-15));
    });
  });
}
