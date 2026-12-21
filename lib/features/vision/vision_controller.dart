import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eggbuddy_vision/eggbuddy_vision.dart';

import '../../core/i18n.dart';
import '../../core/orientation_lock.dart';
import '../../core/permissions.dart';
import '../../core/speech.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../data/event_logger.dart';
import '../../data/models/detection_event.dart';
import '../robot/ble_protocol.dart';
import '../robot/mjpeg.dart';
import '../robot/robot_controller.dart';
import '../../data/providers.dart';
import 'follow_logic.dart';
import 'pose_logic.dart';

enum VisionSource { phone, robot }

/// Short git commit the app was built from (CI passes GIT_SHA), so a test
/// video shows which build is installed.
const _gitSha = String.fromEnvironment('GIT_SHA', defaultValue: 'local');
final String buildId = _gitSha.length > 7 ? _gitSha.substring(0, 7) : _gitSha;

class VisionState {
  const VisionState({
    this.source = VisionSource.phone,
    this.running = false,
    this.starting = false,
    this.cameraReady = false,
    this.frontCamera = true,
    this.exercise = ExerciseType.squat,
    this.reps = 0,
    this.feedback,
    this.lastRepGood = true,
    this.mood,
    this.gesturesOn = false,
    this.gestureCandidate,
    this.gestureProgress = 0,
    this.lastGesture,
    this.fallAlert,
    this.body,
    this.error,
    this.permissionBlocked = false,
    this.debug,
    this.hands = const [],
    this.facePoints,
    this.followOn = false,
    this.followInvert = false,
    this.followAuto = true,
    this.follow,
  });

  final VisionSource source;
  final bool running;
  final bool starting;
  final bool cameraReady;
  final bool frontCamera;
  final ExerciseType exercise;
  final int reps;
  final String? feedback;
  final bool lastRepGood;
  final MoodReading? mood;
  final bool gesturesOn;
  final RobotGesture? gestureCandidate;
  final double gestureProgress;
  final RobotGesture? lastGesture;
  final FallResult? fallAlert;

  /// Latest pose for the skeleton overlay (normalised coordinates).
  final Body? body;
  final String? error;
  final bool permissionBlocked;

  /// Diagnostic line shown under the preview while testing: frame size,
  /// rotation sent to MediaPipe and how many body points were found.
  final String? debug;

  /// Hands found by MediaPipe (21 points each), for drawing.
  final List<HandPts> hands;

  /// 478 MediaPipe face points, for drawing.
  final List<Pt>? facePoints;

  /// "Face me": the robot turns to keep the person in the middle.
  final bool followOn;

  /// Turn the other way (camera or servo mounted the other way round).
  final bool followInvert;

  /// Turn "Face me" on by itself when the robot camera turns on and the
  /// robot is connected (on by default; a setting).
  final bool followAuto;

  /// What "Face me" is doing now (null while it is off).
  final FollowStep? follow;

  EggMood get eggMood => switch (mood?.mood) {
        MoodKind.happy => EggMood.happy,
        MoodKind.sleepy => EggMood.sleepy,
        MoodKind.low => EggMood.sad,
        MoodKind.neutral => EggMood.neutral,
        null => running ? EggMood.neutral : EggMood.sleepy,
      };

  VisionState copyWith({
    VisionSource? source,
    bool? running,
    bool? starting,
    bool? cameraReady,
    bool? frontCamera,
    ExerciseType? exercise,
    int? reps,
    String? Function()? feedback,
    bool? lastRepGood,
    MoodReading? Function()? mood,
    bool? gesturesOn,
    RobotGesture? Function()? gestureCandidate,
    double? gestureProgress,
    RobotGesture? Function()? lastGesture,
    FallResult? Function()? fallAlert,
    Body? Function()? body,
    String? Function()? error,
    bool? permissionBlocked,
    String? Function()? debug,
    List<HandPts>? hands,
    List<Pt>? Function()? facePoints,
    bool? followOn,
    bool? followInvert,
    bool? followAuto,
    FollowStep? Function()? follow,
  }) =>
      VisionState(
        source: source ?? this.source,
        running: running ?? this.running,
        starting: starting ?? this.starting,
        cameraReady: cameraReady ?? this.cameraReady,
        frontCamera: frontCamera ?? this.frontCamera,
        exercise: exercise ?? this.exercise,
        reps: reps ?? this.reps,
        feedback: feedback != null ? feedback() : this.feedback,
        lastRepGood: lastRepGood ?? this.lastRepGood,
        mood: mood != null ? mood() : this.mood,
        gesturesOn: gesturesOn ?? this.gesturesOn,
        gestureCandidate:
            gestureCandidate != null ? gestureCandidate() : this.gestureCandidate,
        gestureProgress: gestureProgress ?? this.gestureProgress,
        lastGesture: lastGesture != null ? lastGesture() : this.lastGesture,
        fallAlert: fallAlert != null ? fallAlert() : this.fallAlert,
        body: body != null ? body() : this.body,
        error: error != null ? error() : this.error,
        permissionBlocked: permissionBlocked ?? this.permissionBlocked,
        debug: debug != null ? debug() : this.debug,
        hands: hands ?? this.hands,
        facePoints: facePoints != null ? facePoints() : this.facePoints,
        followOn: followOn ?? this.followOn,
        followInvert: followInvert ?? this.followInvert,
        followAuto: followAuto ?? this.followAuto,
        follow: follow != null ? follow() : this.follow,
      );
}

/// Runs MediaPipe pose, hand and face landmarks (eggbuddy_vision plugin) on
/// the phone camera or the ESP32-CAM stream and turns the results into reps,
/// mood, gestures and fall alerts.
class VisionController extends Notifier<VisionState> {
  CameraController? _camera;
  StreamSubscription<Uint8List>? _espSub;
  Future<void>? _modelsReady;
  bool _busy = false;
  int _frame = 0;
  String _frameInfo = '';

  RepCounter? _counter;
  final _fall = FallDetector();
  final _gestures = GestureRecognizer();
  final _follower = PersonFollower();
  final _followStop = GestureRecognizer();
  final _moodEstimator = MoodEstimator();
  MoodKind? _loggedMood;
  DateTime _loggedMoodAt = DateTime.fromMillisecondsSinceEpoch(0);
  MoodKind? _pendingMood;
  DateTime? _pendingMoodSince;

  CameraController? get camera => _camera;

  @override
  VisionState build() {
    ref.onDispose(() {
      _stopSources();
      if (_modelsReady != null) unawaited(EggbuddyVision.close().catchError((_) {}));
    });
    _counter = RepCounter.forType(ExerciseType.squat);
    var invert = false;
    var auto = true;
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      invert = prefs.getBool(_kFollowInvert) ?? false;
      auto = prefs.getBool(_kFollowAuto) ?? true;
      // The robot camera turning on or off starts or stops MediaPipe on it.
      ref.listen(espCamProvider.select((c) => c.status),
          (_, s) => _onRobotEyeStatus(s));
    } catch (_) {}
    // The robot connecting while its camera is on starts "Face me".
    ref.listen(robotControllerProvider.select((r) => r.connected), (_, on) {
      if (on) checkAutoFollow();
    });
    // Driving with the buttons always wins over "Face me".
    ref.listen(robotControllerProvider.select((r) => r.holding), (_, held) {
      if (held && state.followOn) setFollow(false);
    });
    return VisionState(followInvert: invert, followAuto: auto);
  }

  static const _kFollowInvert = 'follow_invert';
  static const _kFollowAuto = 'follow_auto';

  // ------------------------------------------------------------- controls

  void setSource(VisionSource s) {
    if (s == state.source) return;
    final wasRunning = state.running;
    stop();
    state = state.copyWith(source: s);
    if (wasRunning) start();
  }

  void setExercise(ExerciseType t) {
    _counter = RepCounter.forType(t);
    state = state.copyWith(exercise: t, reps: 0, feedback: () => null);
  }

  void resetReps() {
    _counter?.reset();
    state = state.copyWith(reps: 0, feedback: () => null);
  }

  void setGestures(bool on) => state = state.copyWith(
      gesturesOn: on, gestureCandidate: () => null, gestureProgress: 0);

  /// Turns "Face me" on or off. Off always stops the robot.
  void setFollow(bool on) {
    if (on == state.followOn) return;
    _follower.reset();
    _followStop.update(Body(const {}, DateTime.now()));
    state = state.copyWith(followOn: on, follow: () => null);
    if (!on) ref.read(robotControllerProvider.notifier).stopPulse();
    ref.read(speechProvider.notifier).say(on
        ? tr('I will turn to face you. Raise both arms to stop me.')
        : tr('Face me is off.'));
  }

  void setFollowInvert(bool on) {
    state = state.copyWith(followInvert: on);
    try {
      ref.read(sharedPreferencesProvider).setBool(_kFollowInvert, on);
    } catch (_) {}
  }

  void setFollowAuto(bool on) {
    state = state.copyWith(followAuto: on);
    try {
      ref.read(sharedPreferencesProvider).setBool(_kFollowAuto, on);
    } catch (_) {}
    if (on) checkAutoFollow();
  }

  /// "Face me" from the robot's own camera (Robot tab): starts MediaPipe on
  /// the robot camera if needed, then turns "Face me" on or off.
  Future<void> followFromRobotEye(bool on) async {
    if (!on) {
      setFollow(false);
      return;
    }
    if (!(state.running && state.source == VisionSource.robot)) {
      if (state.running || state.starting) stop();
      state = state.copyWith(source: VisionSource.robot);
      await start();
      if (!state.running) return;
    }
    setFollow(true);
  }

  /// Turns "Face me" on when the auto setting is on, MediaPipe is watching
  /// the robot camera and the robot is connected. Called when one of those
  /// becomes true (never on every frame, so a manual Stop stays stopped).
  void checkAutoFollow() {
    if (!state.followAuto || state.followOn) return;
    if (!state.running || state.source != VisionSource.robot) return;
    if (!ref.read(robotControllerProvider).connected) return;
    setFollow(true);
  }

  void _onRobotEyeStatus(CamStatus s) {
    if (s == CamStatus.live) {
      if (!state.followAuto || state.starting) return;
      if (state.running) {
        // Already watching (robot camera) or busy with the phone camera.
        checkAutoFollow();
        return;
      }
      state = state.copyWith(source: VisionSource.robot);
      unawaited(start());
    } else if (s == CamStatus.idle || s == CamStatus.error) {
      // Robot camera turned off: stop watching it (this also stops Face me).
      if (state.running && !state.starting && state.source == VisionSource.robot) {
        stop();
      }
    }
  }

  Future<void> flipCamera() async {
    state = state.copyWith(frontCamera: !state.frontCamera);
    if (state.running && state.source == VisionSource.phone) {
      stop();
      await start();
    }
  }

  void dismissFall({required bool ok}) {
    final alert = state.fallAlert;
    state = state.copyWith(fallAlert: () => null);
    _fall.reset();
    if (alert != null) {
      ref.read(eventLoggerProvider).log(
            EventType.fall,
            ok ? 'Fall alert — user said OK' : 'Fall alert — no answer',
            confidence: alert.confidence,
            source: _eventSource,
            meta: {'reason': alert.reason, 'answered': ok},
          );
    }
  }

  Future<void> start() async {
    if (state.running || state.starting) return;
    state = state.copyWith(starting: true, error: () => null, permissionBlocked: false);
    try {
      _modelsReady ??= EggbuddyVision.init();
      try {
        await _modelsReady;
      } catch (e) {
        _modelsReady = null;
        state = state.copyWith(error: () => tr('Could not load the vision models.'));
        rethrow;
      }
      if (state.source == VisionSource.phone) {
        await _startPhoneCamera();
      } else {
        await _startEspCam();
      }
      state = state.copyWith(running: true, starting: false);
      checkAutoFollow();
    } catch (e) {
      debugPrint('vision start: $e');
      _stopSources();
      state = state.copyWith(
        starting: false,
        running: false,
        cameraReady: false,
        error: () => state.error ?? tr('Could not start the camera.'),
      );
    }
  }

  /// Stops the camera and starts it again (fixes a frozen picture). For the
  /// robot camera the Wi-Fi stream itself is reconnected too.
  Future<void> restart() async {
    final robot = state.source == VisionSource.robot;
    stop();
    if (robot) ref.read(espCamProvider.notifier).stop();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await start();
  }

  void stop() {
    _stopSources();
    if (state.followOn) setFollow(false);
    state = state.copyWith(
      running: false,
      starting: false,
      cameraReady: false,
      body: () => null,
      hands: const [],
      facePoints: () => null,
      gestureCandidate: () => null,
      gestureProgress: 0,
    );
  }

  void _stopSources() {
    final cam = _camera;
    _camera = null;
    AppOrientation.phoneCameraOn = false;
    if (cam != null) {
      () async {
        try {
          if (cam.value.isStreamingImages) await cam.stopImageStream();
        } catch (_) {}
        await cam.dispose();
      }();
    }
    _espSub?.cancel();
    _espSub = null;
  }

  // -------------------------------------------------------------- sources

  Future<void> _startPhoneCamera() async {
    final perm = await AppPermissions.camera();
    if (!perm.granted) {
      state = state.copyWith(
        error: () => perm.message,
        permissionBlocked: perm.permanentlyDenied,
      );
      throw StateError('camera permission');
    }
    final cams = await availableCameras();
    if (cams.isEmpty) {
      state = state.copyWith(error: () => tr('No camera found on this phone.'));
      throw StateError('no camera');
    }
    final wanted =
        state.frontCamera ? CameraLensDirection.front : CameraLensDirection.back;
    final desc = cams.firstWhere((c) => c.lensDirection == wanted,
        orElse: () => cams.first);
    final ctrl = CameraController(
      desc,
      ResolutionPreset.medium,
      enableAudio: false,
      // The MediaPipe plugin takes NV21 on Android and BGRA on iOS.
      imageFormatGroup:
          Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.nv21,
    );
    await ctrl.initialize();
    // Keep the screen and the capture upright; see AppOrientation.
    AppOrientation.phoneCameraOn = true;
    try {
      await ctrl.lockCaptureOrientation(DeviceOrientation.portraitUp);
    } catch (e) {
      debugPrint('lockCaptureOrientation: $e');
    }
    _camera = ctrl;
    state = state.copyWith(cameraReady: true);
    await ctrl.startImageStream((img) => _onCameraImage(img, desc, ctrl));
  }

  Future<void> _startEspCam() async {
    final cam = ref.read(espCamProvider.notifier);
    if (ref.read(espCamProvider).status != CamStatus.live) {
      await cam.start();
      final eye = ref.read(espCamProvider);
      if (eye.status == CamStatus.error) {
        state = state.copyWith(error: () => eye.error);
        throw StateError('robot camera');
      }
    }
    _espSub = cam.frames.listen(_onEspFrame);
  }

  static const _orientationDeg = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  void _onCameraImage(
      CameraImage img, CameraDescription desc, CameraController ctrl) {
    if (_busy) return;
    // The iOS camera plugin delivers frames already upright; see
    // cameraFrameRotation.
    final rotationDeg = cameraFrameRotation(
      ios: Platform.isIOS,
      sensorOrientation: desc.sensorOrientation,
      // The capture is locked upright, so use that rather than the live
      // angle (which can be stale after the phone turns).
      deviceOrientationDeg: _orientationDeg[
              ctrl.value.lockedCaptureOrientation ??
                  ctrl.value.deviceOrientation] ??
          0,
      frontCamera: desc.lensDirection == CameraLensDirection.front,
    );
    if (img.planes.isEmpty) return;
    final plane = img.planes.first;
    _frameInfo = '${Platform.isIOS ? 'iOS' : 'Android'} phone '
        '${img.width}x${img.height} rot $rotationDeg';
    _process((runHands, runFace) => EggbuddyVision.detect(
          format: Platform.isIOS ? MpFormat.bgra : MpFormat.nv21,
          bytes: plane.bytes,
          width: img.width,
          height: img.height,
          bytesPerRow: plane.bytesPerRow,
          rotation: rotationDeg,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          hands: runHands,
          face: runFace,
        ));
  }

  Future<void> _onEspFrame(Uint8List jpeg) async {
    if (_busy) return;
    final size = jpegSize(jpeg);
    if (size == null) return;
    _frameInfo = 'ESP32 ${size.$1}x${size.$2}';
    await _process((runHands, runFace) => EggbuddyVision.detect(
          format: MpFormat.jpeg,
          bytes: jpeg,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
          hands: runHands,
          face: runFace,
        ));
  }

  // ------------------------------------------------------------ inference

  EventSource get _eventSource =>
      state.source == VisionSource.phone ? EventSource.phoneCamera : EventSource.espCam;

  /// Runs one detection. Pose runs on every frame; hands every 2nd and face
  /// every 3rd frame to save battery (the last result stays on screen).
  Future<void> _process(
      Future<MpResult> Function(bool runHands, bool runFace) detect) async {
    if (_busy) return;
    _busy = true;
    try {
      _frame++;
      final now = DateTime.now();
      final r = await detect(_frame % 2 == 0, _frame % 3 == 0);
      if (!state.running) return;

      final posePts = r.pose == null
          ? null
          : [for (final l in r.pose!) Pt(l.x, l.y, l.visibility)];
      final body = posePts == null ? null : bodyFromPoseLandmarks(posePts, now);
      _handleBody(body);

      List<HandPts>? hands;
      if (r.handsRan) {
        hands = [
          for (final h in r.hands)
            HandPts(isLeft: h.isLeft, points: [for (final l in h.points) Pt(l.x, l.y)]),
        ];
      }
      List<Pt>? Function()? facePts;
      final face = r.face;
      if (r.faceRan) {
        facePts = () => face == null ? null : [for (final l in face.points) Pt(l.x, l.y)];
        if (face != null) _handleFace(face, now);
      }

      final sure = posePts?.where((p) => p.conf >= Body.minConf).length ?? 0;
      state = state.copyWith(
        hands: hands,
        facePoints: facePts,
        debug: () => '$_frameInfo · body $sure/${posePts?.length ?? 0}'
            ' · hands ${(hands ?? state.hands).length}'
            ' · face ${(r.faceRan ? face != null : state.facePoints != null) ? 1 : 0}'
            ' · build $buildId',
      );
    } catch (e) {
      debugPrint('vision process: $e');
    } finally {
      _busy = false;
    }
  }

  /// Feeds one camera result in, as a frame would (tests only).
  @visibleForTesting
  void debugHandleBody(Body? body) => _handleBody(body);

  void _handleBody(Body? body) {
    _updateFollow(body);
    var next = state.copyWith(body: () => body);
    if (body == null) {
      state = next.copyWith(gestureCandidate: () => null, gestureProgress: 0);
      return;
    }

    // Exercise reps.
    final counter = _counter;
    if (counter != null && state.fallAlert == null) {
      final u = counter.update(body);
      next = next.copyWith(
        reps: u.reps,
        feedback: u.feedback != null ? () => u.feedback : null,
      );
      if (u.repCompleted) {
        next = next.copyWith(lastRepGood: u.goodForm);
        final speech = ref.read(speechProvider.notifier);
        speech.say(u.goodForm ? '${u.reps}' : '${u.reps}. ${u.feedback ?? ''}');
        ref.read(eventLoggerProvider).log(
              EventType.exercise,
              state.exercise == ExerciseType.squat ? 'Squat' : 'Arm raise',
              confidence: u.goodForm ? 0.9 : 0.6,
              source: _eventSource,
              meta: {'rep': u.reps, 'goodForm': u.goodForm},
            );
        if (u.reps > 0 && u.reps % 5 == 0) {
          ref.read(robotControllerProvider.notifier).send(RobotCommand.wiggle);
        }
      } else if (u.feedback != null && !u.goodForm) {
        ref.read(speechProvider.notifier).say(u.feedback!,
            interrupt: false, minGap: const Duration(seconds: 4));
      }
    }

    // Falls (always on while the camera runs).
    if (state.fallAlert == null) {
      final fall = _fall.update(body);
      if (fall != null) {
        next = next.copyWith(fallAlert: () => fall);
        if (state.followOn) setFollow(false);
        next = next.copyWith(followOn: false, follow: () => null);
        ref.read(speechProvider.notifier).say(tr('Are you okay? Tap I am OK if you are fine.'));
        ref.read(robotControllerProvider.notifier).stopDrive();
      }
    }

    // Hand-signal robot control.
    if (state.gesturesOn) {
      final g = _gestures.update(body);
      next = next.copyWith(
        gestureCandidate: () => g.candidate,
        gestureProgress: g.progress,
      );
      if (g.fired != null) {
        next = next.copyWith(lastGesture: () => g.fired);
        _runGesture(g.fired!);
        // The stop signal also turns "Face me" off.
        next = next.copyWith(followOn: state.followOn, follow: () => state.follow);
      }
    }
    state = next;
  }

  void _runGesture(RobotGesture g) {
    final robot = ref.read(robotControllerProvider.notifier);
    switch (g) {
      case RobotGesture.stop:
        if (state.followOn) setFollow(false);
        robot.stopDrive();
      case RobotGesture.forward:
        robot.nudge(DriveDirection.forward);
      case RobotGesture.turnLeft:
        robot.nudge(DriveDirection.left, duration: const Duration(milliseconds: 600));
      case RobotGesture.turnRight:
        robot.nudge(DriveDirection.right, duration: const Duration(milliseconds: 600));
      case RobotGesture.wiggle:
        robot.send(RobotCommand.wiggle);
    }
    ref.read(speechProvider.notifier).say(g.actionText);
    ref.read(eventLoggerProvider).log(
          EventType.gesture,
          '${g.pose}: ${g.action}',
          confidence: 0.8,
          source: _eventSource,
          meta: {'robotConnected': ref.read(robotControllerProvider).connected},
        );
  }

  /// "Face me": one short turn per camera frame towards the person.
  void _updateFollow(Body? body) {
    if (!state.followOn) return;
    final robot = ref.read(robotControllerProvider.notifier);
    // Both arms up for 1 s stops it (also when hand signals are off).
    if (body != null && !state.gesturesOn &&
        _followStop.update(body).fired == RobotGesture.stop) {
      setFollow(false);
      robot.stopDrive();
      return;
    }
    final step = _follower.update(body, body?.time ?? DateTime.now(),
        invert: state.followInvert);
    final turn = step.turn;
    if (turn != null) {
      robot.pulse(turn, step.speed);
    } else {
      robot.stopPulse();
    }
    state = state.copyWith(follow: () => step);
  }

  void _handleFace(MpFace f, DateTime now) {
    final top = f.points.length > 152 ? f.points[10] : null;
    final chin = f.points.length > 152 ? f.points[152] : null;
    final reading = _moodEstimator.update(faceSampleFromMediaPipe(
      time: now,
      blendshapes: f.blendshapes,
      foreheadY: top?.y,
      foreheadZ: top?.z,
      chinY: chin?.y,
      chinZ: chin?.z,
    ));
    if (reading == null) return;
    state = state.copyWith(mood: () => reading);

    // Log a mood once it has been stable for 5 s, and the same mood at most
    // every 10 minutes, so the log isn't flooded.
    if (reading.mood != _pendingMood) {
      _pendingMood = reading.mood;
      _pendingMoodSince = now;
      return;
    }
    final stable = now.difference(_pendingMoodSince!) >= const Duration(seconds: 5);
    final repeatOk = reading.mood != _loggedMood ||
        now.difference(_loggedMoodAt) >= const Duration(minutes: 10);
    if (stable && repeatOk) {
      _loggedMood = reading.mood;
      _loggedMoodAt = now;
      ref.read(eventLoggerProvider).log(
            EventType.mood,
            reading.mood.label,
            confidence: reading.confidence,
            source: _eventSource,
          );
    }
  }
}

final visionControllerProvider =
    NotifierProvider<VisionController, VisionState>(VisionController.new);
