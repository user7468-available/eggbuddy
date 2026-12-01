import 'dart:typed_data';

import 'package:egg_buddy/features/robot/ble_protocol.dart';
import 'package:egg_buddy/features/robot/mjpeg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BLE commands', () {
    test('encode', () {
      expect(const DriveCommand(DriveDirection.forward, 50).encode(), 'F:50');
      expect(const DriveCommand(DriveDirection.backward, 120).encode(), 'B:100');
      expect(const DriveCommand(DriveDirection.left, -5).encode(), 'L:0');
      expect(const DriveCommand(DriveDirection.right, 30).encode(), 'R:30');
      expect(RobotCommand.stop.encode(), 'S');
      expect(RobotCommand.wiggle.encode(), 'W');
      expect(RobotCommand.ping.encode(), 'P');
    });

    test('parse events', () {
      expect((RobotEvent.parse('T:1') as TouchEvent).pressed, isTrue);
      expect((RobotEvent.parse('T:0\r') as TouchEvent).pressed, isFalse);
      expect(RobotEvent.parse('PONG'), isA<PongEvent>());
      final hello = RobotEvent.parse('HELLO:EggBuddy:1.0') as HelloEvent;
      expect(hello.name, 'EggBuddy');
      expect(hello.version, '1.0');
      expect((RobotEvent.parse('OK:F:50') as AckEvent).command, 'F:50');
      expect((RobotEvent.parse('ERR:bad') as ErrorEvent).reason, 'bad');
      expect(RobotEvent.parse('???'), isA<UnknownEvent>());
    });
  });

  group('MJPEG parser', () {
    Uint8List jpeg(int fill) =>
        Uint8List.fromList([0xFF, 0xD8, fill, fill, fill, 0xFF, 0xD9]);

    test('extracts frames from multipart stream', () {
      final p = MjpegFrameParser();
      final header = '--frame\r\nContent-Type: image/jpeg\r\n\r\n'.codeUnits;
      final frames = p.add([...header, ...jpeg(1), ...header, ...jpeg(2)]);
      expect(frames.length, 2);
      expect(frames[0], jpeg(1));
      expect(frames[1], jpeg(2));
    });

    test('handles frames split across chunks, even mid-marker', () {
      final p = MjpegFrameParser();
      final data = [...'--b\r\n\r\n'.codeUnits, ...jpeg(7), ...'--b'.codeUnits];
      final out = <Uint8List>[];
      for (final byte in data) {
        out.addAll(p.add([byte]));
      }
      expect(out.length, 1);
      expect(out.first, jpeg(7));
    });
  });
}
