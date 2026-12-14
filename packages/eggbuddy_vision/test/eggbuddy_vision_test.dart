import 'dart:typed_data';

import 'package:eggbuddy_vision/eggbuddy_vision.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses pose, hands and face from the native map', () {
    final pose = Float32List(33 * 4);
    pose[0] = 0.5; // nose x
    pose[1] = 0.25; // nose y
    pose[3] = 0.9; // nose visibility
    final hand = Float32List(21 * 3)..[60] = 0.75; // pinky tip x
    final face = Float32List(478 * 3);
    final r = MpResult.fromMap({
      'pose': pose,
      'hands': [
        {'label': 'Left', 'score': 0.97, 'points': hand},
      ],
      'face': {
        'points': face,
        'blendshapes': {'mouthSmileLeft': 0.8, 'eyeBlinkLeft': 0.1},
      },
      'handsRan': true,
      'faceRan': true,
    });
    expect(r.pose, hasLength(33));
    expect(r.pose![0].x, closeTo(0.5, 1e-6));
    expect(r.pose![0].visibility, closeTo(0.9, 1e-6));
    expect(r.hands.single.isLeft, isTrue);
    expect(r.hands.single.points, hasLength(21));
    expect(r.hands.single.points[20].x, closeTo(0.75, 1e-6));
    expect(r.face!.points, hasLength(478));
    expect(r.face!.blendshapes['mouthSmileLeft'], closeTo(0.8, 1e-6));
    expect(r.handsRan && r.faceRan, isTrue);
  });

  test('missing parts parse as empty', () {
    final r = MpResult.fromMap(const {});
    expect(r.pose, isNull);
    expect(r.hands, isEmpty);
    expect(r.face, isNull);
  });
}
