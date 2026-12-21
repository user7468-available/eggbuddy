/// "Face me": the robot turns on the spot so its camera keeps the person in
/// the middle of the picture. Pure logic (no Flutter), so it can be tested
/// with made-up bodies.
///
/// The robot has one continuous-rotation servo, so it can only turn, never
/// walk to the person; this logic therefore only ever asks for left/right
/// turns or nothing.
library;

import '../robot/ble_protocol.dart';
import 'pose_logic.dart';

enum FollowStatus {
  /// Person in the middle: the robot stays still.
  centred,
  turningLeft,
  turningRight,

  /// No person for [PersonFollower.lostAfter]: the robot stays still and
  /// does not search on its own.
  lost,
}

class FollowStep {
  const FollowStep(this.status, {this.turn, this.speed = 0, this.x});

  final FollowStatus status;

  /// Which way to turn now, or null to stand still.
  final DriveDirection? turn;

  /// Turn speed 0-100 (only when [turn] is set).
  final int speed;

  /// Smoothed horizontal position of the person, 0 = left edge of the
  /// picture, 1 = right edge (null when nobody is seen).
  final double? x;
}

/// Turns towards the person with a dead zone and hysteresis, so the robot
/// does not wobble: it starts turning when the person is more than
/// [startOffset] from the middle and stops once they are within
/// [stopOffset]. The farther off-centre, the faster (up to [maxSpeed]).
///
/// A frame without a person never turns (a turn based on an old picture
/// could overshoot); after [lostAfter] without one the status is
/// [FollowStatus.lost].
class PersonFollower {
  PersonFollower({
    this.startOffset = 0.15,
    this.stopOffset = 0.07,
    this.minSpeed = 20,
    this.maxSpeed = 35,
    this.smoothing = 0.5,
    this.lostAfter = const Duration(seconds: 1),
  });

  final double startOffset;
  final double stopOffset;
  final int minSpeed;
  final int maxSpeed;

  /// Weight of the newest position (1 = no smoothing).
  final double smoothing;
  final Duration lostAfter;

  double? _x;
  DriveDirection? _turning;
  DateTime? _lastSeen;

  void reset() {
    _x = null;
    _turning = null;
    _lastSeen = null;
  }

  /// Horizontal middle of the person: shoulders and hips, whichever are seen.
  static double? personX(Body b) {
    final s = b.mid(Lm.leftShoulder, Lm.rightShoulder);
    final h = b.mid(Lm.leftHip, Lm.rightHip);
    if (s == null && h == null) return null;
    if (s == null) return h!.x;
    if (h == null) return s.x;
    return (s.x + h.x) / 2;
  }

  /// [invert] swaps left and right, for a camera or servo mounted the other
  /// way round.
  FollowStep update(Body? body, DateTime now, {bool invert = false}) {
    final raw = body == null ? null : personX(body);
    if (raw == null) {
      _turning = null;
      final seen = _lastSeen;
      if (seen == null || now.difference(seen) >= lostAfter) {
        _x = null;
        return const FollowStep(FollowStatus.lost);
      }
      return FollowStep(FollowStatus.centred, x: _x);
    }
    _lastSeen = now;
    final x = _x == null ? raw : smoothing * raw + (1 - smoothing) * _x!;
    _x = x;

    final offset = x - 0.5; // + = person on the right of the picture
    final away = offset.abs();
    final limit = _turning == null ? startOffset : stopOffset;
    if (away <= limit) {
      _turning = null;
      return FollowStep(FollowStatus.centred, x: x);
    }

    var right = offset > 0;
    if (invert) right = !right;
    final dir = right ? DriveDirection.right : DriveDirection.left;
    _turning = dir;
    final t = ((away - stopOffset) / (0.5 - stopOffset)).clamp(0.0, 1.0);
    final speed = (minSpeed + (maxSpeed - minSpeed) * t).round();
    return FollowStep(
      right ? FollowStatus.turningRight : FollowStatus.turningLeft,
      turn: dir,
      speed: speed,
      x: x,
    );
  }
}
