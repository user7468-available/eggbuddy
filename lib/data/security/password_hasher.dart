import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 password hashing with a random 16-byte salt.
///
/// Stored format: `pbkdf2_sha256$<iterations>$<salt b64>$<hash b64>`.
/// The heavy work runs in a background isolate so the UI never freezes.
class PasswordHasher {
  static const int defaultIterations = 60000;
  static const int _keyLength = 32;
  static const String _scheme = 'pbkdf2_sha256';

  static Future<String> hash(String password,
      {int iterations = defaultIterations}) async {
    final salt = _randomBytes(16);
    final pw = utf8.encode(password);
    final dk = await Isolate.run(() => pbkdf2(pw, salt, iterations, _keyLength));
    return '$_scheme\$$iterations\$${base64Encode(salt)}\$${base64Encode(dk)}';
  }

  static Future<bool> verify(String password, String stored) async {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts[0] != _scheme) return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 1) return false;
    final Uint8List salt;
    final Uint8List expected;
    try {
      salt = base64Decode(parts[2]);
      expected = base64Decode(parts[3]);
    } on FormatException {
      return false;
    }
    final pw = utf8.encode(password);
    final dk = await Isolate.run(
        () => pbkdf2(pw, salt, iterations, expected.length));
    return _constantTimeEquals(dk, expected);
  }

  /// RFC 8018 PBKDF2 with HMAC-SHA256.
  static Uint8List pbkdf2(
      List<int> password, List<int> salt, int iterations, int length) {
    final hmac = Hmac(sha256, password);
    const hLen = 32;
    final blocks = (length + hLen - 1) ~/ hLen;
    final out = BytesBuilder(copy: false);
    for (var i = 1; i <= blocks; i++) {
      final block = <int>[
        ...salt,
        (i >> 24) & 0xff,
        (i >> 16) & 0xff,
        (i >> 8) & 0xff,
        i & 0xff,
      ];
      var u = hmac.convert(block).bytes;
      final t = List<int>.of(u);
      for (var j = 1; j < iterations; j++) {
        u = hmac.convert(u).bytes;
        for (var k = 0; k < t.length; k++) {
          t[k] ^= u[k];
        }
      }
      out.add(t);
    }
    return Uint8List.fromList(out.takeBytes().sublist(0, length));
  }

  static Uint8List _randomBytes(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
