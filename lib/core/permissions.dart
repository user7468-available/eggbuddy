import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import 'i18n.dart';

/// Result of a permission request, with a friendly message when denied.
class PermissionResult {
  const PermissionResult(this.granted, [this.message, this.permanentlyDenied = false]);
  final bool granted;
  final String? message;

  /// True when Android won't show the dialog again; send the user to Settings.
  final bool permanentlyDenied;
}

class AppPermissions {
  static int? _sdk;

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  static Future<int> androidSdk() async {
    if (!_isAndroid) return 0;
    return _sdk ??= (await DeviceInfoPlugin().androidInfo).version.sdkInt;
  }

  /// Android 12+ needs BLUETOOTH_SCAN + BLUETOOTH_CONNECT.
  /// Android 11 and lower needs location for BLE scanning instead.
  static Future<PermissionResult> bluetooth() async {
    if (!_isAndroid) return const PermissionResult(true);
    final sdk = await androidSdk();
    final perms = sdk >= 31
        ? [Permission.bluetoothScan, Permission.bluetoothConnect]
        : [Permission.locationWhenInUse];
    final statuses = await perms.request();
    final denied = statuses.values.where((s) => !s.isGranted).toList();
    if (denied.isEmpty) return const PermissionResult(true);
    final permanent = denied.any((s) => s.isPermanentlyDenied);
    return PermissionResult(
      false,
      sdk >= 31
          ? tr('EggBuddy needs "Nearby devices" permission to find your robot.')
          : tr('EggBuddy needs location permission to find Bluetooth devices (Android 11 and older).'),
      permanent,
    );
  }

  static Future<PermissionResult> camera() async {
    final s = await Permission.camera.request();
    if (s.isGranted) return const PermissionResult(true);
    return PermissionResult(
      false,
      tr('EggBuddy needs the camera to count exercises and check on you.'),
      s.isPermanentlyDenied,
    );
  }

  static Future<bool> openSettings() => openAppSettings();
}
