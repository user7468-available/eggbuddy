import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/permissions.dart';
import '../../data/event_logger.dart';
import '../../data/models/detection_event.dart';
import 'ble_protocol.dart';

enum RobotLink { disconnected, connecting, connected }

class FoundRobot {
  const FoundRobot(this.device, this.name, this.rssi);
  final BluetoothDevice device;
  final String name;
  final int rssi;

  /// 0..4 signal bars for the UI.
  int get bars => rssi >= -60
      ? 4
      : rssi >= -70
          ? 3
          : rssi >= -80
              ? 2
              : 1;
}

class RobotState {
  const RobotState({
    this.link = RobotLink.disconnected,
    this.scanning = false,
    this.found = const [],
    this.deviceName,
    this.firmware,
    this.touched = false,
    this.lastTouch,
    this.touchCount = 0,
    this.speed = 50,
    this.driving,
    this.holding = false,
    this.message,
    this.permissionBlocked = false,
  });

  final RobotLink link;
  final bool scanning;
  final List<FoundRobot> found;
  final String? deviceName;
  final String? firmware;
  final bool touched;
  final DateTime? lastTouch;
  final int touchCount;
  final int speed;
  final DriveDirection? driving;

  /// A movement button (or a hand-signal nudge) is driving the robot, as
  /// opposed to a "Face me" pulse. "Face me" turns itself off when this
  /// goes true, so the person's own driving always wins.
  final bool holding;

  /// Friendly status / error text to show the user.
  final String? message;

  /// Permission permanently denied: show "Open settings".
  final bool permissionBlocked;

  bool get connected => link == RobotLink.connected;

  RobotState copyWith({
    RobotLink? link,
    bool? scanning,
    List<FoundRobot>? found,
    String? deviceName,
    String? firmware,
    bool? touched,
    DateTime? lastTouch,
    int? touchCount,
    int? speed,
    DriveDirection? Function()? driving,
    bool? holding,
    String? Function()? message,
    bool? permissionBlocked,
  }) =>
      RobotState(
        link: link ?? this.link,
        scanning: scanning ?? this.scanning,
        found: found ?? this.found,
        deviceName: deviceName ?? this.deviceName,
        firmware: firmware ?? this.firmware,
        touched: touched ?? this.touched,
        lastTouch: lastTouch ?? this.lastTouch,
        touchCount: touchCount ?? this.touchCount,
        speed: speed ?? this.speed,
        driving: driving != null ? driving() : this.driving,
        holding: holding ?? this.holding,
        message: message != null ? message() : this.message,
        permissionBlocked: permissionBlocked ?? this.permissionBlocked,
      );
}

/// Owns the BLE link to the ESP32 robot.
class RobotController extends Notifier<RobotState> {
  BluetoothDevice? _device;
  BluetoothCharacteristic? _cmdChar;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<bool>? _isScanningSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<List<int>>? _notifySub;
  Timer? _repeat;
  Timer? _pulseStop;
  bool _writing = false;

  final _events = StreamController<RobotEvent>.broadcast();

  /// Raw robot events (touch etc.) for other features.
  Stream<RobotEvent> get events => _events.stream;

  @override
  RobotState build() {
    ref.onDispose(() {
      _repeat?.cancel();
      _pulseStop?.cancel();
      _scanSub?.cancel();
      _isScanningSub?.cancel();
      _connSub?.cancel();
      _notifySub?.cancel();
      _events.close();
      _device?.disconnect();
    });
    return const RobotState();
  }

  // ---------------------------------------------------------------- scanning

  Future<void> startScan() async {
    final perm = await AppPermissions.bluetooth();
    if (!perm.granted) {
      state = state.copyWith(
        message: () => perm.message,
        permissionBlocked: perm.permanentlyDenied,
      );
      return;
    }
    state = state.copyWith(permissionBlocked: false, message: () => null);

    if (!await FlutterBluePlus.isSupported) {
      state = state.copyWith(
          message: () => tr('This phone does not support Bluetooth Low Energy.'));
      return;
    }

    var adapter = await FlutterBluePlus.adapterState
        .where((s) => s != BluetoothAdapterState.unknown)
        .first
        .timeout(const Duration(seconds: 3),
            onTimeout: () => BluetoothAdapterState.unknown);
    if (adapter != BluetoothAdapterState.on) {
      try {
        await FlutterBluePlus.turnOn();
        adapter = await FlutterBluePlus.adapterState
            .firstWhere((s) => s == BluetoothAdapterState.on)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        state = state.copyWith(
            message: () => tr('Please turn Bluetooth on, then try again.'));
        return;
      }
    }

    state = state.copyWith(found: const [], scanning: true);
    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.onScanResults.listen((results) {
      final robots = <FoundRobot>[];
      for (final r in results) {
        final name = r.advertisementData.advName.isNotEmpty
            ? r.advertisementData.advName
            : r.device.platformName;
        final isOurs = name.startsWith(RobotBle.deviceName) ||
            r.advertisementData.serviceUuids.contains(RobotBle.serviceUuid);
        if (isOurs) {
          robots.add(FoundRobot(
              r.device, name.isEmpty ? RobotBle.deviceName : name, r.rssi));
        }
      }
      robots.sort((a, b) => b.rssi.compareTo(a.rssi));
      state = state.copyWith(found: robots);
    }, onError: (Object e) {
      state = state.copyWith(message: () => tr('Scan failed: {error}', {'error': e}));
    });
    await _isScanningSub?.cancel();
    _isScanningSub = FlutterBluePlus.isScanning.listen((s) {
      state = state.copyWith(scanning: s);
    });

    try {
      await FlutterBluePlus.startScan(
        // Filters are OR-ed: match by advertised service or by name.
        withServices: [RobotBle.serviceUuid],
        withNames: const [RobotBle.deviceName],
        timeout: const Duration(seconds: 12),
      );
    } catch (e) {
      state = state.copyWith(
          scanning: false, message: () => tr('Scan failed: {error}', {'error': e}));
    }
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    state = state.copyWith(scanning: false);
  }

  // -------------------------------------------------------------- connection

  Future<void> connect(FoundRobot robot) async {
    await stopScan();
    state = state.copyWith(
      link: RobotLink.connecting,
      deviceName: robot.name,
      message: () => null,
    );
    final device = robot.device;
    _device = device;

    await _connSub?.cancel();
    _connSub = device.connectionState.listen((s) {
      if (s == BluetoothConnectionState.disconnected &&
          state.link != RobotLink.disconnected) {
        _onLinkLost();
      }
    });

    try {
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 15),
      );
      final services = await device.discoverServices();
      final service = services.firstWhere(
        (s) => s.uuid == RobotBle.serviceUuid,
        orElse: () => throw StateError('EggBuddy service not found'),
      );
      _cmdChar = service.characteristics
          .firstWhere((c) => c.uuid == RobotBle.commandUuid);
      final eventChar = service.characteristics
          .firstWhere((c) => c.uuid == RobotBle.eventUuid);

      await _notifySub?.cancel();
      _notifySub = eventChar.onValueReceived.listen(_onNotify);
      device.cancelWhenDisconnected(_notifySub!);
      await eventChar.setNotifyValue(true);

      state = state.copyWith(link: RobotLink.connected);
      await send(RobotCommand.ping);
    } catch (e) {
      debugPrint('connect failed: $e');
      await device.disconnect();
      _cmdChar = null;
      state = state.copyWith(
        link: RobotLink.disconnected,
        message: () =>
            tr('Could not connect. Make sure the robot is on and nearby.'),
      );
    }
  }

  Future<void> disconnect() async {
    _repeat?.cancel();
    _pulseStop?.cancel();
    _pulseStop = null;
    if (state.connected) await send(RobotCommand.stop);
    state = state.copyWith(link: RobotLink.disconnected, driving: () => null, holding: false);
    await _device?.disconnect();
    _cmdChar = null;
  }

  void _onLinkLost() {
    _repeat?.cancel();
    _pulseStop?.cancel();
    _pulseStop = null;
    _cmdChar = null;
    state = state.copyWith(
      link: RobotLink.disconnected,
      driving: () => null,
      holding: false,
      touched: false,
      message: () => tr('Robot disconnected.'),
    );
  }

  void _onNotify(List<int> value) {
    final text = utf8.decode(value, allowMalformed: true);
    // A notification may carry several lines.
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final event = RobotEvent.parse(line);
      _events.add(event);
      switch (event) {
        case TouchEvent(:final pressed):
          state = state.copyWith(
            touched: pressed,
            lastTouch: pressed ? DateTime.now() : null,
            touchCount: pressed ? state.touchCount + 1 : null,
          );
          if (pressed) {
            ref.read(eventLoggerProvider).log(
                  EventType.touch,
                  'Head pat',
                  source: EventSource.robot,
                );
          }
        case HelloEvent(:final name, :final version):
          state = state.copyWith(deviceName: name, firmware: version);
        case ErrorEvent(:final reason):
          debugPrint('Robot error: $reason');
        case PongEvent() || AckEvent() || UnknownEvent():
          break;
      }
    }
  }

  // ---------------------------------------------------------------- commands

  Future<bool> send(RobotCommand cmd) async {
    final c = _cmdChar;
    if (c == null || !state.connected) return false;
    if (_writing && cmd is DriveCommand) return true; // skip; next tick resends
    _writing = true;
    try {
      await c.write(
        utf8.encode(cmd.encode()),
        withoutResponse: c.properties.writeWithoutResponse,
      );
      return true;
    } catch (e) {
      debugPrint('write failed: $e');
      return false;
    } finally {
      _writing = false;
    }
  }

  void setSpeed(int speed) => state = state.copyWith(speed: speed);

  /// Start moving and keep re-sending while the button is held.
  void startDrive(DriveDirection dir) {
    _pulseStop?.cancel();
    _pulseStop = null;
    _repeat?.cancel();
    state = state.copyWith(driving: () => dir, holding: true);
    send(DriveCommand(dir, state.speed));
    _repeat = Timer.periodic(RobotBle.repeatInterval, (_) {
      send(DriveCommand(dir, state.speed));
    });
  }

  /// Short timed move (used by hand-gesture commands).
  Future<void> nudge(DriveDirection dir,
      {Duration duration = const Duration(milliseconds: 900)}) async {
    if (!state.connected) return;
    startDrive(dir);
    await Future<void>.delayed(duration);
    if (state.driving == dir) await stopDrive();
  }

  /// A short turn for "Face me": moves for [length], then stops unless
  /// another pulse arrives first. Each camera frame sends one, so with a
  /// slow camera the robot turns a little, waits for the next picture and
  /// never runs on blind. Does nothing while a movement button is held.
  void pulse(DriveDirection dir, int speed,
      {Duration length = const Duration(milliseconds: 300)}) {
    if (!state.connected || _repeat != null) return;
    _pulseStop?.cancel();
    if (state.driving != dir) state = state.copyWith(driving: () => dir);
    send(DriveCommand(dir, speed));
    _pulseStop = Timer(length, () {
      _pulseStop = null;
      if (_repeat == null) stopDrive();
    });
  }

  /// Ends a running [pulse] at once.
  Future<void> stopPulse() async {
    if (_pulseStop == null) return;
    _pulseStop!.cancel();
    _pulseStop = null;
    if (_repeat == null) await stopDrive();
  }

  Future<void> stopDrive() async {
    _pulseStop?.cancel();
    _pulseStop = null;
    _repeat?.cancel();
    _repeat = null;
    state = state.copyWith(driving: () => null, holding: false);
    await send(RobotCommand.stop);
  }

  void clearMessage() => state = state.copyWith(message: () => null);
}

final robotControllerProvider =
    NotifierProvider<RobotController, RobotState>(RobotController.new);
