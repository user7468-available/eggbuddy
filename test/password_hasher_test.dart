import 'dart:convert';

import 'package:egg_buddy/data/security/password_hasher.dart';
import 'package:egg_buddy/features/auth/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';

String _hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('PBKDF2-HMAC-SHA256 matches RFC 7914 test vector', () {
    // RFC 7914 section 11: P="passwd", S="salt", c=1, dkLen=64
    final dk = PasswordHasher.pbkdf2(
        utf8.encode('passwd'), utf8.encode('salt'), 1, 64);
    expect(
      _hex(dk),
      '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc'
      '49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783',
    );
  });

  test('hash then verify', () async {
    final h = await PasswordHasher.hash('secret123', iterations: 1000);
    expect(h.startsWith(r'pbkdf2_sha256$1000$'), isTrue);
    expect(await PasswordHasher.verify('secret123', h), isTrue);
    expect(await PasswordHasher.verify('wrong', h), isFalse);
  });

  test('same password gives different hashes (salted)', () async {
    final a = await PasswordHasher.hash('pw1234', iterations: 500);
    final b = await PasswordHasher.hash('pw1234', iterations: 500);
    expect(a, isNot(b));
  });

  test('malformed stored hash is rejected', () async {
    expect(await PasswordHasher.verify('x', 'garbage'), isFalse);
    expect(await PasswordHasher.verify('x', r'pbkdf2_sha256$abc$$'), isFalse);
  });

  test('validators', () {
    expect(AuthValidators.username('ab'), isNotNull);
    expect(AuthValidators.username('grandma_01'), isNull);
    expect(AuthValidators.password('12345'), isNotNull);
    expect(AuthValidators.password('123456'), isNull);
    expect(AuthValidators.displayName(' '), isNotNull);
  });
}
