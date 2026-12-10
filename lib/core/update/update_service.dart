import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'release_info.dart';

/// Talks to GitHub Releases and hands a downloaded APK to Android's
/// installer. Android shows its own "Install" screen; the app can't (and
/// shouldn't) install silently.
class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _channel = MethodChannel('eggbuddy/update');

  /// Latest published release, or null if there is none or GitHub can't be
  /// reached. Never throws.
  Future<ReleaseInfo?> fetchLatest() async {
    try {
      final res = await _client.get(
        Uri.https('api.github.com', '/repos/$updateRepo/releases/latest'),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'EggBuddy-app',
        },
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final json = jsonDecode(res.body);
      return json is Map<String, dynamic> ? parseRelease(json) : null;
    } catch (_) {
      return null;
    }
  }

  /// The phone's CPU types, most preferred first (Android only).
  Future<List<String>> supportedAbis() async {
    final info = await DeviceInfoPlugin().androidInfo;
    return info.supportedAbis;
  }

  /// Downloads [url] into the app's cache, reporting progress 0..1 (or null
  /// when the size is unknown). Throws on failure.
  Future<File> download(
    String url,
    String version, {
    void Function(double? progress)? onProgress,
  }) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final file = File('${dir.path}/EggBuddy-$version.apk');

    final res = await _client
        .send(http.Request('GET', Uri.parse(url)))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw HttpException('Download failed (${res.statusCode})');
    }
    final total = res.contentLength;
    var received = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(
            total != null && total > 0 ? received / total : null);
      }
    } finally {
      await sink.close();
    }
    if (total != null && total > 0 && received != total) {
      throw const HttpException('Download was cut off');
    }
    return file;
  }

  /// Opens Android's installer for [apk].
  Future<void> install(File apk) =>
      _channel.invokeMethod('installApk', {'path': apk.path});
}
