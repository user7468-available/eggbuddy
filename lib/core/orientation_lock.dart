import 'package:flutter/services.dart';

/// Which ways the app screen may turn.
///
/// While the phone camera is on, the app stays upright. Android camera
/// plugins can keep reporting an old angle after the phone turns, which left
/// the picture and the skeleton sideways until the camera was restarted.
/// Holding the screen upright (and the camera capture with it) avoids that.
class AppOrientation {
  AppOrientation._();

  static bool _phoneCamera = false;

  static bool get phoneCameraOn => _phoneCamera;

  static set phoneCameraOn(bool on) {
    if (on == _phoneCamera) return;
    _phoneCamera = on;
    apply();
  }

  /// Puts back the app's normal rule: upright while the phone camera is on,
  /// otherwise any way.
  static Future<void> apply() => SystemChrome.setPreferredOrientations(
        _phoneCamera ? const [DeviceOrientation.portraitUp] : const [],
      );
}
