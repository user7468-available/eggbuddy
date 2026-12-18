import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/i18n.dart';
import '../../data/providers.dart';

/// Splits a multipart MJPEG byte stream into individual JPEG frames by
/// looking for the JPEG start (FF D8) and end (FF D9) markers. This works
/// with the ESP32-CAM stream regardless of boundary/header details.
class MjpegFrameParser {
  MjpegFrameParser({this.maxBufferBytes = 2 * 1024 * 1024});

  final int maxBufferBytes;
  final BytesBuilder _buf = BytesBuilder(copy: false);
  Uint8List _pending = Uint8List(0);

  List<Uint8List> add(List<int> chunk) {
    _buf.add(_pending);
    _buf.add(chunk);
    var data = _buf.takeBytes();
    final frames = <Uint8List>[];

    var searchFrom = 0;
    while (true) {
      final start = _indexOf(data, 0xD8, searchFrom);
      if (start < 0) {
        // Keep a trailing 0xFF in case the marker is split across chunks.
        data = data.isNotEmpty && data.last == 0xFF
            ? Uint8List.fromList([0xFF])
            : Uint8List(0);
        break;
      }
      final end = _indexOf(data, 0xD9, start + 2);
      if (end < 0) {
        data = Uint8List.sublistView(data, start);
        break;
      }
      frames.add(Uint8List.fromList(Uint8List.sublistView(data, start, end + 2)));
      searchFrom = end + 2;
    }

    _pending = data.length > maxBufferBytes ? Uint8List(0) : data;
    return frames;
  }

  /// Index of the 0xFF that precedes [marker], or -1.
  static int _indexOf(Uint8List d, int marker, int from) {
    for (var i = from; i < d.length - 1; i++) {
      if (d[i] == 0xFF && d[i + 1] == marker) return i;
    }
    return -1;
  }
}

enum CamStatus { idle, connecting, live, error }

class CamState {
  const CamState({
    required this.url,
    this.status = CamStatus.idle,
    this.frame,
    this.fps = 0,
    this.error,
  });

  final String url;
  final CamStatus status;
  final Uint8List? frame;
  final double fps;
  final String? error;

  CamState copyWith({
    String? url,
    CamStatus? status,
    Uint8List? frame,
    double? fps,
    String? Function()? error,
  }) =>
      CamState(
        url: url ?? this.url,
        status: status ?? this.status,
        frame: frame ?? this.frame,
        fps: fps ?? this.fps,
        error: error != null ? error() : this.error,
      );
}

/// Streams the ESP32-CAM MJPEG feed over Wi-Fi. Frames are shared with the
/// vision feature via [frames].
class EspCamController extends Notifier<CamState> {
  static const _urlKey = 'espcam_url';
  static const defaultUrl = 'http://192.168.4.1:81/stream';

  http.Client? _client;
  StreamSubscription<List<int>>? _sub;
  final _frames = StreamController<Uint8List>.broadcast();
  int _frameCount = 0;
  DateTime _fpsWindow = DateTime.now();
  int _generation = 0;

  Stream<Uint8List> get frames => _frames.stream;

  @override
  CamState build() {
    ref.onDispose(() {
      _stopInternal();
      _frames.close();
    });
    final saved =
        ref.read(sharedPreferencesProvider).getString(_urlKey) ?? defaultUrl;
    return CamState(url: saved);
  }

  Future<void> setUrl(String url) async {
    final clean = url.trim();
    await ref.read(sharedPreferencesProvider).setString(_urlKey, clean);
    final wasOn = state.status != CamStatus.idle;
    stop();
    state = state.copyWith(url: clean);
    if (wasOn) await start();
  }

  Future<void> start() async {
    _stopInternal();
    final gen = ++_generation;
    final uri = Uri.tryParse(state.url);
    if (uri == null || !uri.hasScheme) {
      state = state.copyWith(
          status: CamStatus.error, error: () => tr('That camera address looks wrong.'));
      return;
    }
    state = state.copyWith(status: CamStatus.connecting, error: () => null);
    final client = http.Client();
    _client = client;
    try {
      final resp = await client
          .send(http.Request('GET', uri))
          .timeout(const Duration(seconds: 8));
      if (gen != _generation) return;
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}');
      }
      final parser = MjpegFrameParser();
      _frameCount = 0;
      _fpsWindow = DateTime.now();
      _sub = resp.stream.listen(
        (chunk) {
          if (gen != _generation) return;
          for (final f in parser.add(chunk)) {
            _onFrame(f);
          }
        },
        onError: (Object e) => _fail(gen, e),
        onDone: () => _fail(gen, 'Stream ended'),
        cancelOnError: true,
      );
    } catch (e) {
      _fail(gen, e);
    }
  }

  void _onFrame(Uint8List f) {
    _frames.add(f);
    _frameCount++;
    final now = DateTime.now();
    final ms = now.difference(_fpsWindow).inMilliseconds;
    var fps = state.fps;
    if (ms >= 1000) {
      fps = _frameCount * 1000 / ms;
      _frameCount = 0;
      _fpsWindow = now;
    }
    state = state.copyWith(status: CamStatus.live, frame: f, fps: fps);
  }

  void _fail(int gen, Object e) {
    if (gen != _generation) return;
    debugPrint('ESP32-CAM: $e');
    _stopInternal();
    state = state.copyWith(
      status: CamStatus.error,
      error: () =>
          tr('Cannot reach the camera. Check it is on and the phone is on the same Wi-Fi.'),
    );
  }

  /// Turns the stream off and on again (fixes a frozen picture).
  Future<void> restart() async {
    stop();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await start();
  }

  void stop() {
    _generation++;
    _stopInternal();
    state = state.copyWith(status: CamStatus.idle, fps: 0);
  }

  void _stopInternal() {
    _sub?.cancel();
    _sub = null;
    _client?.close();
    _client = null;
  }
}

final espCamProvider =
    NotifierProvider<EspCamController, CamState>(EspCamController.new);
