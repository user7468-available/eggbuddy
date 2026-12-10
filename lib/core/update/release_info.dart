/// Pure logic for the in-app updater: reading a GitHub release, comparing
/// versions and picking the right APK for the phone. No I/O here, so it is
/// easy to unit test.
library;

/// GitHub repository the app checks for new versions.
const updateRepo = 'user7468-available/eggbuddy';

/// APK file names attached to every GitHub release (see
/// .github/workflows/release-android.yml). Keep the two in step.
const apkForAbi = <String, String>{
  'arm64-v8a': 'EggBuddy-android.apk',
  'armeabi-v7a': 'EggBuddy-android-old-phones.apk',
  'x86_64': 'EggBuddy-android-x86_64.apk',
};

class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.notes,
    required this.pageUrl,
    required this.assets,
  });

  /// Version without the leading "v", e.g. "1.2.0".
  final String version;

  /// Release description, trimmed; may be empty.
  final String notes;

  /// The release page on GitHub (manual download fallback).
  final String pageUrl;

  /// Asset file name -> direct download URL.
  final Map<String, String> assets;
}

/// Reads the JSON of `GET /repos/{repo}/releases/latest`. Returns null for
/// drafts, pre-releases or a tag that isn't a version.
ReleaseInfo? parseRelease(Map<String, dynamic> json) {
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = (json['tag_name'] as String?)?.trim() ?? '';
  final version = tag.startsWith('v') ? tag.substring(1) : tag;
  if (parseVersion(version) == null) return null;

  final assets = <String, String>{};
  for (final a in (json['assets'] as List<dynamic>? ?? const [])) {
    if (a is! Map) continue;
    final name = a['name'];
    final url = a['browser_download_url'];
    if (name is String && url is String) assets[name] = url;
  }
  return ReleaseInfo(
    version: version,
    notes: (json['body'] as String? ?? '').trim(),
    pageUrl: json['html_url'] as String? ??
        'https://github.com/$updateRepo/releases/latest',
    assets: assets,
  );
}

/// "1.2.0" -> [1, 2, 0]. Ignores a "+build" suffix. Null if not a version.
List<int>? parseVersion(String v) {
  final core = v.split('+').first.trim();
  if (core.isEmpty) return null;
  final parts = core.split('.');
  final nums = <int>[];
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 0) return null;
    nums.add(n);
  }
  return nums;
}

/// True when [latest] is a higher version than [current].
bool isNewer(String latest, String current) {
  final a = parseVersion(latest);
  final b = parseVersion(current);
  if (a == null || b == null) return false;
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// Download URL of the APK that fits this phone, trying its ABIs in the
/// phone's own order of preference. Null if the release has none.
String? apkUrlFor(List<String> supportedAbis, ReleaseInfo release) {
  for (final abi in supportedAbis) {
    final name = apkForAbi[abi];
    final url = name == null ? null : release.assets[name];
    if (url != null) return url;
  }
  return null;
}
