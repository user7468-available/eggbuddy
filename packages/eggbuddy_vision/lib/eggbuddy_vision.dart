/// On-device MediaPipe pose, hand and face landmarks (see README.md).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One landmark, normalised to the upright image: x, y in 0..1 (top-left
/// origin), z relative depth (smaller = nearer), [visibility] 0..1.
@immutable
class MpLandmark {
  const MpLandmark(this.x, this.y, this.z, [this.visibility = 1]);
  final double x;
  final double y;
  final double z;
  final double visibility;
}

/// A detected hand: 21 landmarks in MediaPipe order (0 wrist … 20 pinky tip).
@immutable
class MpHand {
  const MpHand({required this.isLeft, required this.score, required this.points});

  /// MediaPipe's handedness label. For a mirrored (selfie) image this is the
  /// person's own hand.
  final bool isLeft;
  final double score;
  final List<MpLandmark> points;
}

/// A detected face: 478 landmarks and blendshape scores (e.g. mouthSmileLeft).
@immutable
class MpFace {
  const MpFace({required this.points, required this.blendshapes});
  final List<MpLandmark> points;
  final Map<String, double> blendshapes;
}

@immutable
class MpResult {
  const MpResult({this.pose, this.hands = const [], this.face, this.handsRan = false, this.faceRan = false});

  /// 33 pose landmarks, or null if no person was found (or pose was skipped).
  final List<MpLandmark>? pose;
  final List<MpHand> hands;
  final MpFace? face;

  /// Whether hands / face ran on this frame (they can be skipped to save time).
  final bool handsRan;
  final bool faceRan;

  static const empty = MpResult();

  /// Parses the map sent by the native side.
  factory MpResult.fromMap(Map<Object?, Object?> m) {
    List<MpLandmark> pts(Object? raw, int stride) {
      final v = _floats(raw);
      final out = <MpLandmark>[];
      for (var i = 0; i + stride - 1 < v.length; i += stride) {
        out.add(MpLandmark(v[i], v[i + 1], v[i + 2], stride > 3 ? v[i + 3] : 1));
      }
      return out;
    }

    final poseRaw = m['pose'];
    final hands = <MpHand>[];
    for (final h in (m['hands'] as List<Object?>? ?? const [])) {
      final hm = h! as Map<Object?, Object?>;
      hands.add(MpHand(
        isLeft: (hm['label'] as String?)?.toLowerCase() == 'left',
        score: (hm['score'] as num?)?.toDouble() ?? 0,
        points: pts(hm['points'], 3),
      ));
    }
    MpFace? face;
    final fm = m['face'] as Map<Object?, Object?>?;
    if (fm != null) {
      final blend = <String, double>{};
      (fm['blendshapes'] as Map<Object?, Object?>? ?? const {}).forEach((k, v) {
        if (k is String && v is num) blend[k] = v.toDouble();
      });
      face = MpFace(points: pts(fm['points'], 3), blendshapes: blend);
    }
    return MpResult(
      pose: poseRaw == null ? null : pts(poseRaw, 4),
      hands: hands,
      face: face,
      handsRan: m['handsRan'] == true,
      faceRan: m['faceRan'] == true,
    );
  }
}

List<double> _floats(Object? raw) {
  if (raw is Float32List) return raw;
  if (raw is Float64List) return raw;
  if (raw is List) return [for (final x in raw) (x as num).toDouble()];
  return const [];
}

/// Image formats [EggbuddyVision.detect] accepts.
enum MpFormat { bgra, nv21, jpeg }

class EggbuddyVision {
  EggbuddyVision._();

  static const _channel = MethodChannel('eggbuddy/vision');

  static const poseModel = 'assets/models/pose_landmarker_full.task';
  static const handModel = 'assets/models/hand_landmarker.task';
  static const faceModel = 'assets/models/face_landmarker.task';

  /// Loads the three MediaPipe models (Flutter asset paths). Safe to call again.
  static Future<void> init({
    String pose = poseModel,
    String hands = handModel,
    String face = faceModel,
  }) =>
      _channel.invokeMethod<void>('init', {'pose': pose, 'hands': hands, 'face': face});

  /// Runs the models on one frame.
  ///
  /// [rotation] is how far (degrees, clockwise) the frame must be turned to
  /// be upright; 0 for iOS camera frames and JPEGs. Landmarks are returned for
  /// the upright image. [timestampMs] must increase from call to call.
  static Future<MpResult> detect({
    required MpFormat format,
    required Uint8List bytes,
    required int timestampMs,
    int width = 0,
    int height = 0,
    int bytesPerRow = 0,
    int rotation = 0,
    bool pose = true,
    bool hands = true,
    bool face = true,
  }) async {
    final res = await _channel.invokeMapMethod<Object?, Object?>('detect', {
      'format': format.name,
      'bytes': bytes,
      'width': width,
      'height': height,
      'bytesPerRow': bytesPerRow,
      'rotation': rotation,
      'timestampMs': timestampMs,
      'pose': pose,
      'hands': hands,
      'face': face,
    });
    return res == null ? MpResult.empty : MpResult.fromMap(res);
  }

  static Future<void> close() => _channel.invokeMethod<void>('close');
}
