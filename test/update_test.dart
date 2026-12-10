import 'package:egg_buddy/core/update/release_info.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _release({
  String tag = 'v1.2.0',
  bool draft = false,
  bool prerelease = false,
  List<String> assets = const [
    'EggBuddy-android.apk',
    'EggBuddy-android-old-phones.apk',
  ],
}) =>
    {
      'tag_name': tag,
      'draft': draft,
      'prerelease': prerelease,
      'body': '  New games.  ',
      'html_url': 'https://github.com/x/y/releases/tag/$tag',
      'assets': [
        for (final a in assets)
          {'name': a, 'browser_download_url': 'https://dl/$a'},
      ],
    };

void main() {
  group('isNewer', () {
    test('compares numerically, not as text', () {
      expect(isNewer('1.10.0', '1.9.0'), isTrue);
      expect(isNewer('1.2.0', '1.1.0'), isTrue);
      expect(isNewer('2.0.0', '1.99.99'), isTrue);
    });

    test('same or older is not newer', () {
      expect(isNewer('1.1.0', '1.1.0'), isFalse);
      expect(isNewer('1.0.9', '1.1.0'), isFalse);
    });

    test('missing parts count as zero, build suffix ignored', () {
      expect(isNewer('1.2', '1.2.0'), isFalse);
      expect(isNewer('1.2.1', '1.2'), isTrue);
      expect(isNewer('1.2.0+9', '1.2.0'), isFalse);
    });

    test('garbage is never newer', () {
      expect(isNewer('latest', '1.0.0'), isFalse);
      expect(isNewer('1.2.0', ''), isFalse);
    });
  });

  group('parseRelease', () {
    test('reads version, notes and assets', () {
      final r = parseRelease(_release())!;
      expect(r.version, '1.2.0');
      expect(r.notes, 'New games.');
      expect(r.assets['EggBuddy-android.apk'], 'https://dl/EggBuddy-android.apk');
    });

    test('skips drafts, pre-releases and non-version tags', () {
      expect(parseRelease(_release(draft: true)), isNull);
      expect(parseRelease(_release(prerelease: true)), isNull);
      expect(parseRelease(_release(tag: 'nightly')), isNull);
    });

    test('tag without v works', () {
      expect(parseRelease(_release(tag: '1.3.0'))!.version, '1.3.0');
    });
  });

  group('apkUrlFor', () {
    final r = parseRelease(_release())!;

    test('64-bit phone gets the main APK', () {
      expect(apkUrlFor(['arm64-v8a', 'armeabi-v7a', 'armeabi'], r),
          'https://dl/EggBuddy-android.apk');
    });

    test('old 32-bit phone gets the old-phones APK', () {
      expect(apkUrlFor(['armeabi-v7a', 'armeabi'], r),
          'https://dl/EggBuddy-android-old-phones.apk');
    });

    test('no matching file gives null', () {
      expect(apkUrlFor(['x86_64'], r), isNull);
      expect(apkUrlFor(const [], r), isNull);
    });
  });
}
