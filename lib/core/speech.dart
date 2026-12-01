import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../data/providers.dart';

/// On-device text-to-speech (free, offline). Reads questions and exercise
/// feedback aloud for users who find small text hard to read.
class Speech extends Notifier<bool> {
  static const _key = 'voice_on';
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  bool build() {
    ref.onDispose(_tts.stop);
    return ref.watch(sharedPreferencesProvider).getBool(_key) ?? true;
  }

  Future<void> setEnabled(bool on) async {
    state = on;
    await ref.read(sharedPreferencesProvider).setBool(_key, on);
    if (!on) await _tts.stop();
  }

  Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.42); // slower for clarity
      await _tts.setPitch(1.05);
    } catch (e) {
      debugPrint('TTS init: $e');
    }
  }

  /// Speak [text]. With [interrupt] false, skips if something was said in
  /// the last [minGap] (avoids talking over itself during exercise).
  Future<void> say(String text,
      {bool interrupt = true, Duration minGap = Duration.zero}) async {
    if (!state) return;
    final now = DateTime.now();
    if (!interrupt && now.difference(_last) < minGap) return;
    _last = now;
    await _init();
    try {
      if (interrupt) await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      debugPrint('TTS speak: $e');
    }
  }

  Future<void> stop() => _tts.stop();
}

final speechProvider = NotifierProvider<Speech, bool>(Speech.new);
