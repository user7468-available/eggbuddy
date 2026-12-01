import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// EggBuddy BLE protocol (must match firmware/esp32_robot/esp32_robot.ino).
///
/// Uses Nordic-UART-style UUIDs so generic apps such as "nRF Connect" or
/// "Serial Bluetooth Terminal" can also talk to the robot when debugging.
///
/// Phone -> robot (write to [commandUuid]), UTF-8 text, one command per write:
///   F:<0-100>  forward at speed
///   B:<0-100>  backward at speed
///   L:<0-100>  turn left at speed
///   R:<0-100>  turn right at speed
///   S          stop
///   W          wiggle (happy reaction)
///   P          ping
///
/// Robot -> phone (notify on [eventUuid]):
///   HELLO:{name}:{version}  sent once after notifications are enabled
///   T:1 / T:0               TTP223 touched / released
///   OK:{cmd}                command accepted
///   PONG                    reply to P
///   ERR:{reason}            bad command
///
/// Safety: the robot stops by itself if it gets no movement command for 1 s,
/// so the app re-sends the current movement every 250 ms while a button is held.
class RobotBle {
  static const deviceName = 'EggBuddy';
  static final serviceUuid = Guid('6e400001-b5a3-f393-e0a9-e50e24dcca9e');
  static final commandUuid = Guid('6e400002-b5a3-f393-e0a9-e50e24dcca9e');
  static final eventUuid = Guid('6e400003-b5a3-f393-e0a9-e50e24dcca9e');

  static const repeatInterval = Duration(milliseconds: 250);
}

enum DriveDirection {
  forward('F'),
  backward('B'),
  left('L'),
  right('R');

  const DriveDirection(this.code);
  final String code;
}

sealed class RobotCommand {
  const RobotCommand();
  String encode();

  static const stop = StopCommand();
  static const wiggle = WiggleCommand();
  static const ping = PingCommand();
}

class DriveCommand extends RobotCommand {
  const DriveCommand(this.direction, this.speed);
  final DriveDirection direction;
  final int speed;

  @override
  String encode() => '${direction.code}:${speed.clamp(0, 100)}';
}

class StopCommand extends RobotCommand {
  const StopCommand();
  @override
  String encode() => 'S';
}

class WiggleCommand extends RobotCommand {
  const WiggleCommand();
  @override
  String encode() => 'W';
}

class PingCommand extends RobotCommand {
  const PingCommand();
  @override
  String encode() => 'P';
}

sealed class RobotEvent {
  const RobotEvent();

  static RobotEvent parse(String raw) {
    final s = raw.trim();
    if (s == 'T:1') return const TouchEvent(true);
    if (s == 'T:0') return const TouchEvent(false);
    if (s == 'PONG') return const PongEvent();
    if (s.startsWith('HELLO:')) {
      final parts = s.split(':');
      return HelloEvent(
        name: parts.length > 1 ? parts[1] : '',
        version: parts.length > 2 ? parts[2] : '',
      );
    }
    if (s.startsWith('OK:')) return AckEvent(s.substring(3));
    if (s.startsWith('ERR:')) return ErrorEvent(s.substring(4));
    return UnknownEvent(s);
  }
}

class TouchEvent extends RobotEvent {
  const TouchEvent(this.pressed);
  final bool pressed;
}

class PongEvent extends RobotEvent {
  const PongEvent();
}

class HelloEvent extends RobotEvent {
  const HelloEvent({required this.name, required this.version});
  final String name;
  final String version;
}

class AckEvent extends RobotEvent {
  const AckEvent(this.command);
  final String command;
}

class ErrorEvent extends RobotEvent {
  const ErrorEvent(this.reason);
  final String reason;
}

class UnknownEvent extends RobotEvent {
  const UnknownEvent(this.raw);
  final String raw;
}
