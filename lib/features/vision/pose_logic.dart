import 'dart:math' as math;

import '../../core/i18n.dart';

/// Pure-Dart vision logic (no Flutter / MediaPipe types) so it can be unit
/// tested. Coordinates are normalised 0..1 over the upright image
/// (x right, y down). "left"/"right" are the PERSON's left and right.

enum Lm {
  nose,
  leftShoulder,
  rightShoulder,
  leftElbow,
  rightElbow,
  leftWrist,
  rightWrist,
  leftHip,
  rightHip,
  leftKnee,
  rightKnee,
  leftAnkle,
  rightAnkle,
}

class Pt {
  const Pt(this.x, this.y, [this.conf = 1]);
  final double x;
  final double y;
  final double conf;
}

class Body {
  const Body(this.points, this.time, [this.all = const []]);
  final Map<Lm, Pt> points;
  final DateTime time;

  /// All 33 pose landmarks in MediaPipe order (see [poseConnections]),
  /// for drawing the full skeleton. Empty when not available.
  final List<Pt> all;

  static const minConf = 0.5;

  Pt? operator [](Lm lm) {
    final p = points[lm];
    return (p != null && p.conf >= minConf) ? p : null;
  }

  Pt? mid(Lm a, Lm b) {
    final pa = this[a], pb = this[b];
    if (pa == null && pb == null) return null;
    if (pa == null) return pb;
    if (pb == null) return pa;
    return Pt((pa.x + pb.x) / 2, (pa.y + pb.y) / 2, math.min(pa.conf, pb.conf));
  }

  /// Angle ABC in degrees (at B), or null if a point is missing.
  double? angle(Lm a, Lm b, Lm c) {
    final pa = this[a], pb = this[b], pc = this[c];
    if (pa == null || pb == null || pc == null) return null;
    return angleDeg(pa, pb, pc);
  }

  /// Torso tilt from vertical in degrees (0 = upright, 90 = lying).
  double? torsoTilt() {
    final s = mid(Lm.leftShoulder, Lm.rightShoulder);
    final h = mid(Lm.leftHip, Lm.rightHip);
    if (s == null || h == null) return null;
    final dx = (s.x - h.x).abs();
    final dy = (h.y - s.y).abs();
    return math.atan2(dx, dy) * 180 / math.pi;
  }

  double? shoulderWidth() {
    final l = this[Lm.leftShoulder], r = this[Lm.rightShoulder];
    if (l == null || r == null) return null;
    return (l.x - r.x).abs();
  }
}

double angleDeg(Pt a, Pt b, Pt c) {
  final v1x = a.x - b.x, v1y = a.y - b.y;
  final v2x = c.x - b.x, v2y = c.y - b.y;
  final dot = v1x * v2x + v1y * v2y;
  final m = math.sqrt(v1x * v1x + v1y * v1y) * math.sqrt(v2x * v2x + v2y * v2y);
  if (m == 0) return 180;
  return math.acos((dot / m).clamp(-1.0, 1.0)) * 180 / math.pi;
}

double? _avg(Iterable<double?> xs) {
  final v = xs.whereType<double>().toList();
  if (v.isEmpty) return null;
  return v.reduce((a, b) => a + b) / v.length;
}

// --------------------------------------------------------------- exercise

enum ExerciseType {
  none,
  squat,
  armRaise;

  /// Shown in the current language.
  String get label => switch (this) {
        ExerciseType.none => tr('Just watch'),
        ExerciseType.squat => tr('Sit-to-stand / squat'),
        ExerciseType.armRaise => tr('Arm raises'),
      };
}

class RepUpdate {
  const RepUpdate({
    required this.reps,
    this.repCompleted = false,
    this.goodForm = true,
    this.feedback,
    this.phase,
  });
  final int reps;
  final bool repCompleted;
  final bool goodForm;
  final String? feedback;

  /// "up" / "down" (for the UI).
  final String? phase;
}

/// Counts reps with hysteresis and gives simple form tips.
abstract class RepCounter {
  int reps = 0;
  RepUpdate update(Body body);
  void reset() => reps = 0;

  static RepCounter? forType(ExerciseType t) => switch (t) {
        ExerciseType.squat => SquatCounter(),
        ExerciseType.armRaise => ArmRaiseCounter(),
        ExerciseType.none => null,
      };
}

class SquatCounter extends RepCounter {
  static const upAngle = 155.0;
  static const downAngle = 110.0;
  static const goodDepth = 120.0;

  bool _down = false;
  bool _descending = false;
  double _minAngle = 180;
  double _maxTilt = 0;

  @override
  RepUpdate update(Body body) {
    final knee = _avg([
      body.angle(Lm.leftHip, Lm.leftKnee, Lm.leftAnkle),
      body.angle(Lm.rightHip, Lm.rightKnee, Lm.rightAnkle),
    ]);
    if (knee == null) {
      return RepUpdate(reps: reps, feedback: tr('Step back so I can see your legs'));
    }
    final tilt = body.torsoTilt() ?? 0;

    if (knee < upAngle - 10) {
      _descending = true;
      _minAngle = math.min(_minAngle, knee);
      _maxTilt = math.max(_maxTilt, tilt);
    }
    if (knee <= downAngle) _down = true;

    if (knee >= upAngle && _descending) {
      // Back at the top: finish this attempt.
      final reachedDepth = _down || _minAngle <= goodDepth;
      final leanedTooFar = _maxTilt > 50;
      final attemptMin = _minAngle;
      _descending = false;
      _down = false;
      _minAngle = 180;
      _maxTilt = 0;
      if (attemptMin > 140) {
        return RepUpdate(reps: reps, phase: 'up'); // tiny wobble, ignore
      }
      if (!reachedDepth) {
        return RepUpdate(
            reps: reps, phase: 'up', goodForm: false,
            feedback: tr('Bend your knees a little more'));
      }
      reps++;
      return RepUpdate(
        reps: reps,
        repCompleted: true,
        goodForm: !leanedTooFar,
        phase: 'up',
        feedback: leanedTooFar ? tr('Good! Try to keep your chest up') : tr('Great rep!'),
      );
    }
    return RepUpdate(
      reps: reps,
      phase: _descending ? 'down' : 'up',
      feedback: tilt > 55 && _descending ? tr('Keep your chest up') : null,
    );
  }

  @override
  void reset() {
    super.reset();
    _down = false;
    _descending = false;
    _minAngle = 180;
    _maxTilt = 0;
  }
}

class ArmRaiseCounter extends RepCounter {
  static const upAngle = 140.0;
  static const downAngle = 50.0;

  bool _up = false;
  bool _bentWhileUp = false;
  bool _unevenWhileUp = false;

  @override
  RepUpdate update(Body body) {
    final l = body.angle(Lm.leftHip, Lm.leftShoulder, Lm.leftElbow);
    final r = body.angle(Lm.rightHip, Lm.rightShoulder, Lm.rightElbow);
    final shoulder = _avg([l, r]);
    if (shoulder == null) {
      return RepUpdate(reps: reps, feedback: tr('Face me so I can see your arms'));
    }
    final elbow = _avg([
      body.angle(Lm.leftShoulder, Lm.leftElbow, Lm.leftWrist),
      body.angle(Lm.rightShoulder, Lm.rightElbow, Lm.rightWrist),
    ]);

    if (!_up && shoulder >= upAngle) {
      _up = true;
      _bentWhileUp = elbow != null && elbow < 140;
      _unevenWhileUp = l != null && r != null && (l - r).abs() > 35;
      reps++;
      final good = !_bentWhileUp && !_unevenWhileUp;
      return RepUpdate(
        reps: reps,
        repCompleted: true,
        goodForm: good,
        phase: 'up',
        feedback: _bentWhileUp
            ? tr('Nice! Try to straighten your arms')
            : _unevenWhileUp
                ? tr('Nice! Lift both arms together')
                : tr('Great reach!'),
      );
    }
    if (_up && shoulder <= downAngle) {
      _up = false;
      return RepUpdate(reps: reps, phase: 'down', feedback: tr('Arms down — and up again'));
    }
    return RepUpdate(reps: reps, phase: _up ? 'up' : 'down');
  }

  @override
  void reset() {
    super.reset();
    _up = false;
  }
}

// ------------------------------------------------------------------ falls

class FallResult {
  const FallResult(this.confidence, this.reason);
  final double confidence;
  final String reason;
}

/// Heuristic fall detector:
///  A) the hips drop fast (> 25 % of image height in < 1 s) and the body
///     then stays tilted / low for 1.5 s, or
///  B) the person is lying (torso tilt > 65°) near the floor for 4 s.
/// Either only counts if a standing person was seen in the last
/// [uprightWindow]: a pile of clothes or a person already lying in bed never
/// stood up, so it does not raise an alert. One alert per [cooldown].
class FallDetector {
  FallDetector({
    this.cooldown = const Duration(seconds: 30),
    this.uprightWindow = const Duration(minutes: 2),
  });

  final Duration cooldown;
  final Duration uprightWindow;
  final _history = <(DateTime, double)>[]; // hip y over the last 1.2 s
  DateTime? _dropAt;
  DateTime? _lyingSince;
  DateTime? _lastAlert;
  DateTime? _uprightAt;

  FallResult? update(Body body) {
    final hip = body.mid(Lm.leftHip, Lm.rightHip);
    final tilt = body.torsoTilt();
    final now = body.time;
    if (hip == null) return null;

    _history.add((now, hip.y));
    _history.removeWhere(
        (e) => now.difference(e.$1) > const Duration(milliseconds: 1200));

    final minY = _history.map((e) => e.$2).reduce(math.min);
    if (hip.y - minY > 0.25) _dropAt ??= now;

    final lying = (tilt != null && tilt > 65) || hip.y > 0.8;
    if (!lying && tilt != null && tilt < 30) _uprightAt = now;
    if (lying) {
      _lyingSince ??= now;
    } else {
      _lyingSince = null;
      if (_dropAt != null && now.difference(_dropAt!) > const Duration(seconds: 3)) {
        _dropAt = null; // dropped but got back up
      }
    }

    if (_lastAlert != null && now.difference(_lastAlert!) < cooldown) {
      return null;
    }
    if (_uprightAt == null || now.difference(_uprightAt!) > uprightWindow) {
      return null; // never seen standing: not a fall
    }

    if (_dropAt != null &&
        _lyingSince != null &&
        now.difference(_lyingSince!) >= const Duration(milliseconds: 1500)) {
      _fire(now);
      return const FallResult(0.85, 'Sudden drop, then lying still');
    }
    if (_lyingSince != null &&
        now.difference(_lyingSince!) >= const Duration(seconds: 4) &&
        tilt != null &&
        tilt > 65) {
      _fire(now);
      return const FallResult(0.6, 'Lying down for a while');
    }
    return null;
  }

  void _fire(DateTime now) {
    _lastAlert = now;
    _dropAt = null;
    _lyingSince = null;
    _history.clear();
  }

  /// After the person answered: they must be seen standing again before
  /// the next alert.
  void reset() {
    _history.clear();
    _dropAt = null;
    _lyingSince = null;
    _uprightAt = null;
  }
}

// --------------------------------------------------------------- gestures

enum RobotGesture {
  stop('Both hands up', 'Stop'),
  forward('One hand up', 'Come forward'),
  turnLeft('Left arm out', 'Turn left'),
  turnRight('Right arm out', 'Turn right'),
  wiggle('Both arms out', 'Wiggle');

  const RobotGesture(this.pose, this.action);

  /// English, for the event log and the recorded voice list.
  final String pose;
  final String action;

  /// [pose] in the current language.
  String get poseText => switch (this) {
        RobotGesture.stop => tr('Both hands up'),
        RobotGesture.forward => tr('One hand up'),
        RobotGesture.turnLeft => tr('Left arm out'),
        RobotGesture.turnRight => tr('Right arm out'),
        RobotGesture.wiggle => tr('Both arms out'),
      };

  /// [action] in the current language (shown and spoken).
  String get actionText => switch (this) {
        RobotGesture.stop => tr('Stop'),
        RobotGesture.forward => tr('Come forward'),
        RobotGesture.turnLeft => tr('Turn left'),
        RobotGesture.turnRight => tr('Turn right'),
        RobotGesture.wiggle => tr('Wiggle'),
      };
}

class GestureUpdate {
  const GestureUpdate({this.candidate, this.progress = 0, this.fired});
  final RobotGesture? candidate;

  /// 0..1 how long the pose has been held.
  final double progress;
  final RobotGesture? fired;
}

/// Pose-based "hand signals". A gesture must be held for [hold] to fire,
/// then there is a [cooldown] before the next one.
class GestureRecognizer {
  GestureRecognizer({
    this.hold = const Duration(milliseconds: 1000),
    this.cooldown = const Duration(milliseconds: 2500),
  });

  final Duration hold;
  final Duration cooldown;
  RobotGesture? _current;
  DateTime? _since;
  DateTime? _lastFire;

  static RobotGesture? classify(Body b) {
    final nose = b[Lm.nose];
    final ls = b[Lm.leftShoulder], rs = b[Lm.rightShoulder];
    final lw = b[Lm.leftWrist], rw = b[Lm.rightWrist];
    if (nose == null || ls == null || rs == null) return null;
    final sw = (ls.x - rs.x).abs();
    if (sw < 0.03) return null; // side-on or too far

    bool above(Pt? w) => w != null && w.y < nose.y - sw * 0.2;
    bool out(Pt? w, Pt s) =>
        w != null &&
        (w.y - s.y).abs() < sw * 0.6 &&
        (w.x - s.x).abs() > sw * 1.1;

    final lUp = above(lw), rUp = above(rw);
    final lOut = out(lw, ls), rOut = out(rw, rs);

    if (lUp && rUp) return RobotGesture.stop;
    if (lOut && rOut) return RobotGesture.wiggle;
    if (lUp || rUp) return RobotGesture.forward;
    if (lOut) return RobotGesture.turnLeft;
    if (rOut) return RobotGesture.turnRight;
    return null;
  }

  GestureUpdate update(Body body) {
    final now = body.time;
    final g = classify(body);
    if (g != _current) {
      _current = g;
      _since = now;
    }
    if (g == null || _since == null) return const GestureUpdate();
    if (_lastFire != null && now.difference(_lastFire!) < cooldown) {
      return GestureUpdate(candidate: g, progress: 0);
    }
    final held = now.difference(_since!);
    final p = (held.inMilliseconds / hold.inMilliseconds).clamp(0.0, 1.0);
    if (held >= hold) {
      _lastFire = now;
      _since = now;
      return GestureUpdate(candidate: g, progress: 1, fired: g);
    }
    return GestureUpdate(candidate: g, progress: p);
  }
}

// -------------------------------------------------------------------- mood

enum MoodKind {
  happy('Happy'),
  neutral('Calm'),
  sleepy('Sleepy'),
  low('A bit down');

  const MoodKind(this.label);

  /// English, for the event log.
  final String label;

  /// [label] in the current language.
  String get shownLabel => switch (this) {
        MoodKind.happy => tr('Happy'),
        MoodKind.neutral => tr('Calm'),
        MoodKind.sleepy => tr('Sleepy'),
        MoodKind.low => tr('A bit down'),
      };

  /// "You look happy" etc., in the current language.
  String get lookLine => switch (this) {
        MoodKind.happy => tr('You look happy'),
        MoodKind.neutral => tr('You look calm'),
        MoodKind.sleepy => tr('You look sleepy'),
        MoodKind.low => tr('You look a bit down'),
      };
}

class FaceSample {
  const FaceSample({
    required this.time,
    this.smile,
    this.leftEyeOpen,
    this.rightEyeOpen,
    this.headPitch,
  });
  final DateTime time;
  final double? smile;
  final double? leftEyeOpen;
  final double? rightEyeOpen;

  /// Degrees; negative = looking down.
  final double? headPitch;
}

class MoodReading {
  const MoodReading(this.mood, this.confidence);
  final MoodKind mood;
  final double confidence;
}

/// The face model gives smile and eye-open scores (MediaPipe blendshapes), so mood is an
/// estimate: smiling = happy, eyes closed = sleepy, no smile + head down for
/// a while = "a bit down", otherwise calm. Smoothed over a short window.
class MoodEstimator {
  MoodEstimator({this.window = const Duration(seconds: 4)});
  final Duration window;
  final _samples = <FaceSample>[];

  MoodReading? update(FaceSample s) {
    _samples.add(s);
    _samples.removeWhere((x) => s.time.difference(x.time) > window);
    if (_samples.length < 3) return null;

    double mean(double? Function(FaceSample) f) {
      final v = _samples.map(f).whereType<double>().toList();
      return v.isEmpty ? double.nan : v.reduce((a, b) => a + b) / v.length;
    }

    final smile = mean((x) => x.smile);
    final eyes = mean((x) => _avg([x.leftEyeOpen, x.rightEyeOpen]));
    final pitch = mean((x) => x.headPitch);

    if (!smile.isNaN && smile > 0.6) return MoodReading(MoodKind.happy, smile);
    if (!eyes.isNaN && eyes < 0.25) return MoodReading(MoodKind.sleepy, 1 - eyes);
    if (!smile.isNaN && smile < 0.1 && !pitch.isNaN && pitch < -15) {
      return MoodReading(MoodKind.low, 0.5);
    }
    return MoodReading(MoodKind.neutral, smile.isNaN ? 0.5 : 1 - smile);
  }
}

// ------------------------------------------------------- full-body skeleton

/// Number of MediaPipe pose landmarks (same set and order as MediaPipe
/// Pose: 0 nose … 32 right foot index).
const poseLandmarkCount = 33;

/// Lines between landmarks, as drawn by MediaPipe Pose (POSE_CONNECTIONS):
/// face, arms and hands, torso, legs and feet.
const poseConnections = <(int, int)>[
  // face
  (0, 1), (1, 2), (2, 3), (3, 7), (0, 4), (4, 5), (5, 6), (6, 8), (9, 10),
  // shoulders, arms, hands
  (11, 12), (11, 13), (13, 15), (15, 17), (15, 19), (15, 21), (17, 19),
  (12, 14), (14, 16), (16, 18), (16, 20), (16, 22), (18, 20),
  // torso
  (11, 23), (12, 24), (23, 24),
  // legs, feet
  (23, 25), (24, 26), (25, 27), (26, 28), (27, 29), (28, 30), (29, 31),
  (30, 32), (27, 31), (28, 32),
];

/// True for lines between face landmarks (drawn thinner).
bool isFaceConnection((int, int) c) => c.$1 <= 10 && c.$2 <= 10;

// ------------------------------------------------------- MediaPipe mapping

/// MediaPipe Pose index of each point the rep/fall/gesture logic uses.
const mediaPipePoseIndex = <Lm, int>{
  Lm.nose: 0,
  Lm.leftShoulder: 11,
  Lm.rightShoulder: 12,
  Lm.leftElbow: 13,
  Lm.rightElbow: 14,
  Lm.leftWrist: 15,
  Lm.rightWrist: 16,
  Lm.leftHip: 23,
  Lm.rightHip: 24,
  Lm.leftKnee: 25,
  Lm.rightKnee: 26,
  Lm.leftAnkle: 27,
  Lm.rightAnkle: 28,
};

/// Builds a [Body] from the 33 MediaPipe pose landmarks (already normalised).
Body bodyFromPoseLandmarks(List<Pt> all, DateTime t) {
  final pts = <Lm, Pt>{
    for (final e in mediaPipePoseIndex.entries)
      if (e.value < all.length) e.key: all[e.value],
  };
  return Body(pts, t, all.length == poseLandmarkCount ? all : const []);
}

/// One hand: 21 MediaPipe landmarks (0 wrist, 4 thumb tip, 8 index tip,
/// 12 middle tip, 16 ring tip, 20 pinky tip).
class HandPts {
  const HandPts({required this.isLeft, required this.points});
  final bool isLeft;
  final List<Pt> points;
}

const handLandmarkCount = 21;

/// MediaPipe HAND_CONNECTIONS: palm, then each finger from base to tip.
const handConnections = <(int, int)>[
  // palm
  (0, 1), (0, 5), (5, 9), (9, 13), (13, 17), (0, 17),
  // thumb
  (1, 2), (2, 3), (3, 4),
  // index
  (5, 6), (6, 7), (7, 8),
  // middle
  (9, 10), (10, 11), (11, 12),
  // ring
  (13, 14), (14, 15), (15, 16),
  // pinky
  (17, 18), (18, 19), (19, 20),
];

/// MediaPipe Face Landmarker gives 478 points (468 mesh + 10 iris).
const faceLandmarkCount = 478;

/// Face outline lines from MediaPipe's FACEMESH_CONTOURS (+ irises): face oval,
/// eyebrows, eyes, irises and lips.
const faceContourConnections = <(int, int)>[
  // face oval
  (10, 338), (338, 297), (297, 332), (332, 284), (284, 251), (251, 389),
  (389, 356), (356, 454), (454, 323), (323, 361), (361, 288), (288, 397),
  (397, 365), (365, 379), (379, 378), (378, 400), (400, 377), (377, 152),
  (152, 148), (148, 176), (176, 149), (149, 150), (150, 136), (136, 172),
  (172, 58), (58, 132), (132, 93), (93, 234), (234, 127), (127, 162),
  (162, 21), (21, 54), (54, 103), (103, 67), (67, 109), (109, 10),
  // lips
  (61, 146), (146, 91), (91, 181), (181, 84), (84, 17), (17, 314),
  (314, 405), (405, 321), (321, 375), (375, 291), (61, 185), (185, 40),
  (40, 39), (39, 37), (37, 0), (0, 267), (267, 269), (269, 270),
  (270, 409), (409, 291), (78, 95), (95, 88), (88, 178), (178, 87),
  (87, 14), (14, 317), (317, 402), (402, 318), (318, 324), (324, 308),
  (78, 191), (191, 80), (80, 81), (81, 82), (82, 13), (13, 312),
  (312, 311), (311, 310), (310, 415), (415, 308),
  // left eye
  (263, 249), (249, 390), (390, 373), (373, 374), (374, 380), (380, 381),
  (381, 382), (382, 362), (263, 466), (466, 388), (388, 387), (387, 386),
  (386, 385), (385, 384), (384, 398), (398, 362),
  // left eyebrow
  (276, 283), (283, 282), (282, 295), (295, 285), (300, 293), (293, 334),
  (334, 296), (296, 336),
  // right eye
  (33, 7), (7, 163), (163, 144), (144, 145), (145, 153), (153, 154),
  (154, 155), (155, 133), (33, 246), (246, 161), (161, 160), (160, 159),
  (159, 158), (158, 157), (157, 173), (173, 133),
  // right eyebrow
  (46, 53), (53, 52), (52, 65), (65, 55), (70, 63), (63, 105), (105, 66),
  (66, 107),
  // irises
  (474, 475), (475, 476), (476, 477), (477, 474),
  (469, 470), (470, 471), (471, 472), (472, 469),
];

/// Turns MediaPipe face blendshapes into the [FaceSample] the mood logic uses.
///
/// smile = mean of mouthSmileLeft/Right; eye open = 1 - eyeBlink.
/// [headPitch] is estimated from the 3D landmarks (forehead 10, chin 152):
/// tilting the head down moves the forehead towards the camera and the chin
/// away, giving a negative angle (like ML Kit's headEulerAngleX).
FaceSample faceSampleFromMediaPipe({
  required DateTime time,
  required Map<String, double> blendshapes,
  double? foreheadY,
  double? foreheadZ,
  double? chinY,
  double? chinZ,
}) {
  double? avg2(String a, String b) {
    final x = blendshapes[a], y = blendshapes[b];
    if (x == null && y == null) return null;
    return ((x ?? y!) + (y ?? x!)) / 2;
  }

  double? open(String blink) {
    final v = blendshapes[blink];
    return v == null ? null : (1 - v).clamp(0.0, 1.0);
  }

  double? pitch;
  if (foreheadY != null && foreheadZ != null && chinY != null && chinZ != null) {
    final dy = chinY - foreheadY;
    final dz = chinZ - foreheadZ;
    if (dy.abs() > 1e-6) pitch = -math.atan2(dz, dy) * 180 / math.pi;
  }

  return FaceSample(
    time: time,
    smile: avg2('mouthSmileLeft', 'mouthSmileRight'),
    leftEyeOpen: open('eyeBlinkLeft'),
    rightEyeOpen: open('eyeBlinkRight'),
    headPitch: pitch,
  );
}

// ------------------------------------------------------- phone camera frames

/// Rotation (degrees) of a phone-camera frame for MediaPipe.
///
/// Android hands over raw sensor frames, so the sensor and device angles are
/// combined. The iOS camera plugin already rotates every frame to the device
/// orientation (and mirrors the front camera), so the frame is upright: 0.
int cameraFrameRotation({
  required bool ios,
  required int sensorOrientation,
  required int deviceOrientationDeg,
  required bool frontCamera,
}) {
  if (ios) {
    return 0;
  }
  return frontCamera
      ? (sensorOrientation + deviceOrientationDeg) % 360
      : (sensorOrientation - deviceOrientationDeg + 360) % 360;
}

/// Whether the skeleton must be flipped to line up with the camera preview.
/// Only Android front-camera frames are unmirrored; iOS frames already are.
bool mirrorPhoneSkeleton({required bool ios, required bool frontCamera}) =>
    frontCamera && !ios;

// ------------------------------------------------------------------ jpeg

/// Reads (width, height) from a JPEG's SOF marker, or null.
(int, int)? jpegSize(List<int> b) {
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) {
      i++;
      continue;
    }
    final marker = b[i + 1];
    if (marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      i += 2;
      continue;
    }
    final len = (b[i + 2] << 8) | b[i + 3];
    final isSof = marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isSof) {
      final h = (b[i + 5] << 8) | b[i + 6];
      final w = (b[i + 7] << 8) | b[i + 8];
      return (w, h);
    }
    i += 2 + len;
  }
  return null;
}
