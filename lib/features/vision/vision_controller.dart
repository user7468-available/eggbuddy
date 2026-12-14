import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/permissions.dart';
import '../../core/speech.dart';
import '../../core/widgets/egg_mascot.dart';
import '../../data/event_logger.dart';
import '../../data/models/detection_event.dart';
import '../robot/ble_protocol.dart';
import '../robot/mjpeg.dart';
import '../robot/robot_controller.dart';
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
  /// rotation sent to ML Kit and how many body points were found.
  final String? debug;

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
      );
}

/// Runs ML Kit pose + face detection on the phone camera or the ESP32-CAM
/// stream and turns the results into reps, mood, gestures and fall alerts.
class VisionController extends Notifier<VisionState> {
  CameraController? _camera;
  StreamSubscription<Uint8List>? _espSub;
  PoseDetector? _pose;
  FaceDetector? _face;
  bool _busy = false;
  int _frame = 0;
  int _tmpIndex = 0;
  String? _tmpDir;
  String _frameInfo = '';

  RepCounter? _counter;
  final _fall = FallDetector();
  final _gestures = GestureRecognizer();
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
      _pose?.close();
      _face?.close();
    });
    _counter = RepCounter.forType(ExerciseType.squat);
    return const VisionState();
  }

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
    _pose ??= PoseDetector(
      options: PoseDetectorOptions(
        mode: PoseDetectionMode.stream,
        model: PoseDetectionModel.base,
      ),
    );
    _face ??= FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: true,
        performanceMode: FaceDetectorMode.fast,
        minFaceSize: 0.15,
      ),
    );
    try {
      if (state.source == VisionSource.phone) {
        await _startPhoneCamera();
      } else {
        await _startEspCam();
      }
      state = state.copyWith(running: true, starting: false);
    } catch (e) {
      debugPrint('vision start: $e');
      _stopSources();
      state = state.copyWith(
        starting: false,
        running: false,
        cameraReady: false,
        error: () => state.error ?? 'Could not start the camera.',
      );
    }
  }

  void stop() {
    _stopSources();
    state = state.copyWith(
      running: false,
      starting: false,
      cameraReady: false,
      body: () => null,
      gestureCandidate: () => null,
      gestureProgress: 0,
    );
  }

  void _stopSources() {
    final cam = _camera;
    _camera = null;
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
      state = state.copyWith(error: () => 'No camera found on this phone.');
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
      // ML Kit wants NV21 on Android and BGRA on iOS.
      imageFormatGroup:
          Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.nv21,
    );
    await ctrl.initialize();
    _camera = ctrl;
    state = state.copyWith(cameraReady: true);
    await ctrl.startImageStream((img) => _onCameraImage(img, desc, ctrl));
  }

  Future<void> _startEspCam() async {
    final cam = ref.read(espCamProvider.notifier);
    if (ref.read(espCamProvider).status != CamStatus.live) {
      await cam.start();
    }
    _tmpDir ??= (await getTemporaryDirectory()).path;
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
      deviceOrientationDeg: _orientationDeg[ctrl.value.deviceOrientation] ?? 0,
      frontCamera: desc.lensDirection == CameraLensDirection.front,
    );
    final rotation = InputImageRotationValue.fromRawValue(rotationDeg) ??
        InputImageRotation.rotation0deg;
    if (img.planes.isEmpty) return;
    final plane = img.planes.first;
    final input = InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(img.width.toDouble(), img.height.toDouble()),
        rotation: rotation,
        format: Platform.isIOS ? InputImageFormat.bgra8888 : InputImageFormat.nv21,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
    _frameInfo = '${Platform.isIOS ? 'iOS' : 'Android'} phone '
        '${img.width}x${img.height} rot $rotationDeg';
    final upright = rotationDeg == 90 || rotationDeg == 270;
    final w = upright ? img.height : img.width;
    final h = upright ? img.width : img.height;
    _process(input, w.toDouble(), h.toDouble());
  }

  Future<void> _onEspFrame(Uint8List jpeg) async {
    if (_busy || _tmpDir == null) return;
    final size = jpegSize(jpeg);
    if (size == null) return;
    _busy = true;
    try {
      // ML Kit on Android takes JPEGs via a file path.
      _tmpIndex = (_tmpIndex + 1) % 2;
      final file = File(p.join(_tmpDir!, 'espcam_$_tmpIndex.jpg'));
      await file.writeAsBytes(jpeg, flush: false);
      _busy = false;
      _frameInfo = 'ESP32 ${size.$1}x${size.$2}';
      await _process(InputImage.fromFilePath(file.path),
          size.$1.toDouble(), size.$2.toDouble());
    } catch (e) {
      debugPrint('esp frame: $e');
      _busy = false;
    }
  }

  // ------------------------------------------------------------ inference

  EventSource get _eventSource =>
      state.source == VisionSource.phone ? EventSource.phoneCamera : EventSource.espCam;

  Future<void> _process(InputImage input, double w, double h) async {
    if (_busy) return;
    _busy = true;
    try {
      _frame++;
      final now = DateTime.now();
      final poses = await _pose!.processImage(input);
      Body? body;
      if (poses.isNotEmpty) {
        body = _toBody(poses.first, w, h, now);
      }
      final pts = (body == null || body.all.isEmpty) ? body?.points.values : body.all;
      final sure = pts?.where((p) => p.conf >= Body.minConf).length ?? 0;
      final all = pts?.length ?? 0;
      final debugLine = '$_frameInfo · body $sure/$all · build $buildId';
      // Face/mood every 3rd frame to save battery.
      List<Face>? faces;
      if (_frame % 3 == 0) {
        faces = await _face!.processImage(input);
      }
      if (!state.running) return;
      _handleBody(body);
      if (faces != null && faces.isNotEmpty) _handleFace(faces.first, now);
      final faceInfo = faces == null ? '' : ' · face ${faces.length}';
      state = state.copyWith(debug: () => '$debugLine$faceInfo');
    } catch (e) {
      debugPrint('vision process: $e');
    } finally {
      _busy = false;
    }
  }

  static const _map = {
    PoseLandmarkType.nose: Lm.nose,
    PoseLandmarkType.leftShoulder: Lm.leftShoulder,
    PoseLandmarkType.rightShoulder: Lm.rightShoulder,
    PoseLandmarkType.leftElbow: Lm.leftElbow,
    PoseLandmarkType.rightElbow: Lm.rightElbow,
    PoseLandmarkType.leftWrist: Lm.leftWrist,
    PoseLandmarkType.rightWrist: Lm.rightWrist,
    PoseLandmarkType.leftHip: Lm.leftHip,
    PoseLandmarkType.rightHip: Lm.rightHip,
    PoseLandmarkType.leftKnee: Lm.leftKnee,
    PoseLandmarkType.rightKnee: Lm.rightKnee,
    PoseLandmarkType.leftAnkle: Lm.leftAnkle,
    PoseLandmarkType.rightAnkle: Lm.rightAnkle,
  };

  Body _toBody(Pose pose, double w, double h, DateTime t) {
    final pts = <Lm, Pt>{};
    pose.landmarks.forEach((type, lm) {
      final key = _map[type];
      if (key != null) pts[key] = Pt(lm.x / w, lm.y / h, lm.likelihood);
    });
    // All 33 landmarks, in ML Kit's (= MediaPipe's) order, for the full skeleton.
    final all = <Pt>[];
    for (final type in PoseLandmarkType.values) {
      final lm = pose.landmarks[type];
      if (lm == null) break;
      all.add(Pt(lm.x / w, lm.y / h, lm.likelihood));
    }
    return Body(pts, t, all.length == poseLandmarkCount ? all : const []);
  }

  void _handleBody(Body? body) {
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
        ref.read(speechProvider.notifier).say('Are you okay? Tap I am OK if you are fine.');
        ref.read(robotControllerProvider.notifier).send(RobotCommand.stop);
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
      }
    }
    state = next;
  }

  void _runGesture(RobotGesture g) {
    final robot = ref.read(robotControllerProvider.notifier);
    switch (g) {
      case RobotGesture.stop:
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
    ref.read(speechProvider.notifier).say(g.action);
    ref.read(eventLoggerProvider).log(
          EventType.gesture,
          '${g.pose}: ${g.action}',
          confidence: 0.8,
          source: _eventSource,
          meta: {'robotConnected': ref.read(robotControllerProvider).connected},
        );
  }

  void _handleFace(Face f, DateTime now) {
    final reading = _moodEstimator.update(FaceSample(
      time: now,
      smile: f.smilingProbability,
      leftEyeOpen: f.leftEyeOpenProbability,
      rightEyeOpen: f.rightEyeOpenProbability,
      headPitch: f.headEulerAngleX,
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
