import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../data/providers.dart';
import 'i18n.dart';
import 'voice_clips.dart';

/// Which narrator reads things aloud.
@immutable
class NarratorSettings {
  const NarratorSettings({this.recorded = true, this.gender = NarratorGender.female});

  /// true: the recorded EggBuddy voice (ElevenLabs) where a clip exists.
  /// false: always the phone's own voice.
  final bool recorded;
  final NarratorGender gender;

  NarratorSettings copyWith({bool? recorded, NarratorGender? gender}) =>
      NarratorSettings(recorded: recorded ?? this.recorded, gender: gender ?? this.gender);
}

class NarratorController extends Notifier<NarratorSettings> {
  static const _kRecorded = 'narrator_recorded';
  static const _kGender = 'narrator_gender';

  @override
  NarratorSettings build() {
    final p = ref.watch(sharedPreferencesProvider);
    return NarratorSettings(
      recorded: p.getBool(_kRecorded) ?? true,
      gender: NarratorGender.values.firstWhere(
        (g) => g.name == p.getString(_kGender),
        orElse: () => NarratorGender.female,
      ),
    );
  }

  Future<void> setRecorded(bool v) async {
    state = state.copyWith(recorded: v);
    await ref.read(sharedPreferencesProvider).setBool(_kRecorded, v);
  }

  Future<void> setGender(NarratorGender g) async {
    state = state.copyWith(gender: g);
    await ref.read(sharedPreferencesProvider).setString(_kGender, g.name);
  }
}

final narratorProvider =
    NotifierProvider<NarratorController, NarratorSettings>(NarratorController.new);

/// The recorded clips shipped in the app (empty until they are recorded).
final voiceLibraryProvider = FutureProvider<VoiceLibrary>((ref) => VoiceLibrary.load());

/// What the "Test voice" button says.
const narratorTestLine = 'Hello! I am your EggBuddy narrator.';

/// [narratorTestLine] in the app's language.
String narratorTestText() => tr('Hello! I am your EggBuddy narrator.');

/// Phone voice names that are known to be male or female, for phones that
/// do not say. Android Google voices use short codes; iOS uses names.
const _maleHints = ['iom', 'iol', 'tpd', 'daniel', 'alex', 'fred', 'aaron', 'arthur', 'gordon', 'rishi', 'oliver'];
const _femaleHints = ['sfg', 'tpf', 'tpc', 'iob', 'iog', 'samantha', 'karen', 'moira', 'tessa', 'martha', 'serena', 'nicky'];

/// Picks an English phone voice of [gender] from flutter_tts's voice list.
@visibleForTesting
Map<String, String>? pickPhoneVoice(List<dynamic> voices, NarratorGender gender,
    [AppLanguage lang = AppLanguage.en]) {
  String? sexOf(Map v) {
    final g = '${v['gender'] ?? ''}'.toLowerCase();
    if (g.contains('female')) return 'female';
    if (g.contains('male')) return 'male';
    final n = '${v['name'] ?? ''}'.toLowerCase();
    if (n.contains('female')) return 'female';
    if (n.contains('male')) return 'male';
    if (_femaleHints.any(n.contains)) return 'female';
    if (_maleHints.any(n.contains)) return 'male';
    return null;
  }

  Map? best;
  var bestScore = -1;
  for (final v in voices) {
    if (v is! Map) continue;
    final locale = '${v['locale'] ?? ''}'.toLowerCase().replaceAll('_', '-');
    if (!locale.startsWith(lang.code)) continue;
    if (sexOf(v) != gender.name) continue;
    final score = (locale == lang.ttsLocale.toLowerCase() ? 2 : 0) +
        ('${v['name']}'.toLowerCase().contains('network') ? 0 : 1);
    if (score > bestScore) {
      best = v;
      bestScore = score;
    }
  }
  if (best == null) return null;
  return {'name': '${best['name']}', 'locale': '${best['locale']}'};
}

/// Reads questions and exercise feedback aloud for users who find small
/// text hard to read. Uses the recorded EggBuddy voice when the line has
/// been recorded, otherwise the phone's text-to-speech (free, offline).
class Speech extends Notifier<bool> {
  static const _key = 'voice_on';
  final FlutterTts _tts = FlutterTts();
  AudioPlayer? _player;
  bool _ready = false;
  NarratorGender? _phoneGender;
  AppLanguage? _phoneLang;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  /// Bumped on every new line or stop, so an old clip queue gives up.
  int _turn = 0;
  bool _playing = false;

  @override
  bool build() {
    ref.onDispose(() {
      _tts.stop();
      _player?.dispose();
    });
    // Start loading the clip list early.
    ref.read(voiceLibraryProvider);
    return ref.watch(sharedPreferencesProvider).getBool(_key) ?? true;
  }

  Future<void> setEnabled(bool on) async {
    state = on;
    await ref.read(sharedPreferencesProvider).setBool(_key, on);
    if (!on) await stop();
  }

  Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.setSpeechRate(0.42); // slower for clarity
      await _tts.setPitch(1.05);
    } catch (e) {
      debugPrint('TTS init: $e');
    }
  }

  /// Matches the phone voice to the chosen narrator, as far as the phone
  /// allows. Without a male phone voice, a lower pitch is used instead.
  Future<void> _matchPhoneVoice(NarratorGender g) async {
    final lang = appLanguage;
    if (_phoneGender == g && _phoneLang == lang) return;
    _phoneGender = g;
    _phoneLang = lang;
    try {
      await _tts.setLanguage(lang.ttsLocale);
      final voices = await _tts.getVoices;
      final pick = voices is List ? pickPhoneVoice(voices, g, lang) : null;
      if (pick != null) await _tts.setVoice(pick);
      await _tts.setPitch(g == NarratorGender.male && pick == null ? 0.8 : 1.05);
    } catch (e) {
      debugPrint('TTS voice: $e');
    }
  }

  /// Speak [text]. With [interrupt] false, skips if something was said in
  /// the last [minGap] (avoids talking over itself during exercise).
  /// The recorded voice is used once it is fully recorded; [sample] lets the
  /// Settings "Test voice" play it before then.
  Future<void> say(String text,
      {bool interrupt = true, Duration minGap = Duration.zero, bool sample = false}) async {
    if (!state) return;
    final now = DateTime.now();
    if (!interrupt && (now.difference(_last) < minGap || _playing)) return;
    _last = now;
    final narrator = ref.read(narratorProvider);
    final turn = ++_turn;

    // The recorded voice is English only for now.
    if (narrator.recorded && appLanguage == AppLanguage.en) {
      final lib = ref.read(voiceLibraryProvider).value ?? VoiceLibrary.empty;
      final clips = sample || lib.complete(narrator.gender)
          ? lib.assetsFor(text, narrator.gender)
          : null;
      if (clips != null) {
        if (interrupt) await _stopSound();
        await _playClips(clips, turn);
        return;
      }
    }

    await _init();
    await _matchPhoneVoice(narrator.gender);
    try {
      if (interrupt) await _stopSound();
      if (turn != _turn) return;
      await _tts.speak(text);
    } catch (e) {
      debugPrint('TTS speak: $e');
    }
  }

  Future<void> _playClips(List<String> clips, int turn) async {
    final player = _player ??= AudioPlayer();
    _playing = true;
    try {
      for (final c in clips) {
        if (turn != _turn) return;
        final done = player.onPlayerComplete.first;
        await player.play(AssetSource(c));
        await done.timeout(const Duration(seconds: 12), onTimeout: () {});
      }
    } catch (e) {
      debugPrint('Narrator clip: $e');
    } finally {
      if (turn == _turn) _playing = false;
    }
  }

  Future<void> _stopSound() async {
    _playing = false;
    try {
      await _tts.stop();
      await _player?.stop();
    } catch (e) {
      debugPrint('Stop sound: $e');
    }
  }

  Future<void> stop() {
    _turn++;
    return _stopSound();
  }
}

final speechProvider = NotifierProvider<Speech, bool>(Speech.new);
