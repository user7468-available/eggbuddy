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
  const NarratorSettings(
      {this.recorded = true, this.gender = NarratorGender.female, this.slow = false});

  /// true: the recorded EggBuddy voice (ElevenLabs) where a clip exists.
  /// false: always the phone's own voice.
  final bool recorded;
  final NarratorGender gender;

  /// Phone voice speaks a little slower than normal.
  final bool slow;

  NarratorSettings copyWith({bool? recorded, NarratorGender? gender, bool? slow}) =>
      NarratorSettings(
          recorded: recorded ?? this.recorded,
          gender: gender ?? this.gender,
          slow: slow ?? this.slow);
}

class NarratorController extends Notifier<NarratorSettings> {
  static const _kRecorded = 'narrator_recorded';
  static const _kGender = 'narrator_gender';
  static const _kSlow = 'narrator_slow';

  @override
  NarratorSettings build() {
    final p = ref.watch(sharedPreferencesProvider);
    return NarratorSettings(
      recorded: p.getBool(_kRecorded) ?? true,
      gender: NarratorGender.values.firstWhere(
        (g) => g.name == p.getString(_kGender),
        orElse: () => NarratorGender.female,
      ),
      slow: p.getBool(_kSlow) ?? false,
    );
  }

  Future<void> setRecorded(bool v) async {
    state = state.copyWith(recorded: v);
    await ref.read(sharedPreferencesProvider).setBool(_kRecorded, v);
  }

  Future<void> setSlow(bool v) async {
    state = state.copyWith(slow: v);
    await ref.read(sharedPreferencesProvider).setBool(_kSlow, v);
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
const _maleHints = ['iom', 'iol', 'tpd', 'daniel', 'alex', 'aaron', 'arthur', 'gordon', 'rishi', 'oliver'];
const _femaleHints = ['sfg', 'tpf', 'tpc', 'iob', 'iog', 'samantha', 'karen', 'moira', 'tessa', 'martha', 'serena', 'nicky'];

/// Old and novelty iPhone voices (Fred, Zarvox, Bells, the "Eloquence"
/// voices…) sound like robots, so they are never picked.
const _roboticIds = ['speech.synthesis', 'eloquence'];
const _roboticNames = [
  'albert', 'bad news', 'bahh', 'bells', 'boing', 'bubbles', 'cellos', 'fred', 'good news',
  'jester', 'junior', 'kathy', 'organ', 'ralph', 'superstar', 'trinoids', 'whisper', 'wobble',
  'zarvox', 'eddy', 'flo', 'grandma', 'grandpa', 'reed', 'rocko', 'sandy', 'shelley',
];

/// How natural a phone voice sounds, from what the phone reports
/// (iPhone: premium / enhanced / default; Android: very high … very low).
int _quality(Map v) => switch ('${v['quality'] ?? ''}'.toLowerCase()) {
      'premium' || 'very high' => 4,
      'enhanced' || 'high' => 3,
      'normal' => 2,
      'low' || 'very low' => 0,
      _ => 1,
    };

/// The phone voice to read with, and whether it is the narrator's gender.
@immutable
class PhoneVoicePick {
  const PhoneVoicePick(this.voice, {required this.genderMatch});
  final Map<String, String> voice;
  final bool genderMatch;
}

/// Picks the most natural phone voice for [lang] from flutter_tts's voice
/// list: the narrator's [gender] if the phone has one, then the best
/// quality, then voices that work without internet.
@visibleForTesting
PhoneVoicePick? pickPhoneVoice(List<dynamic> voices, NarratorGender gender,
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
  var bestMatch = false;
  for (final v in voices) {
    if (v is! Map) continue;
    final locale = '${v['locale'] ?? ''}'.toLowerCase().replaceAll('_', '-');
    if (!locale.startsWith(lang.code)) continue;
    final id = '${v['identifier'] ?? ''}'.toLowerCase();
    final name = '${v['name'] ?? ''}'.toLowerCase();
    if (_roboticIds.any(id.contains) || _roboticNames.contains(name)) continue;
    final match = sexOf(v) == gender.name;
    final local = '${v['network_required']}' != '1' && !name.contains('network');
    final score = (match ? 100 : 0) +
        _quality(v) * 10 +
        (local ? 15 : 0) +
        (locale == lang.ttsLocale.toLowerCase() ? 2 : 0);
    if (score > bestScore) {
      best = v;
      bestScore = score;
      bestMatch = match;
    }
  }
  if (best == null) return null;
  return PhoneVoicePick({
    'name': '${best['name']}',
    'locale': '${best['locale']}',
    if (best['identifier'] != null) 'identifier': '${best['identifier']}',
  }, genderMatch: bestMatch);
}

/// Phone speaking speed: normal, or a little slower.
double phoneSpeechRate({required bool slow}) => slow ? 0.42 : 0.5;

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
  bool? _phoneSlow;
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
      await _tts.setPitch(1.0);
    } catch (e) {
      debugPrint('TTS init: $e');
    }
  }

  /// Matches the phone voice to the chosen narrator, language and speed, as
  /// far as the phone allows. Without a male phone voice, a slightly lower
  /// pitch is used instead.
  Future<void> _matchPhoneVoice(NarratorSettings n) async {
    final lang = appLanguage;
    if (_phoneSlow != n.slow) {
      _phoneSlow = n.slow;
      try {
        await _tts.setSpeechRate(phoneSpeechRate(slow: n.slow));
      } catch (e) {
        debugPrint('TTS rate: $e');
      }
    }
    final g = n.gender;
    if (_phoneGender == g && _phoneLang == lang) return;
    _phoneGender = g;
    _phoneLang = lang;
    try {
      await _tts.setLanguage(lang.ttsLocale);
      final voices = await _tts.getVoices;
      final pick = voices is List ? pickPhoneVoice(voices, g, lang) : null;
      if (pick != null) await _tts.setVoice(pick.voice);
      final lower = g == NarratorGender.male && !(pick?.genderMatch ?? false);
      await _tts.setPitch(lower ? 0.9 : 1.0);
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
    await _matchPhoneVoice(narrator);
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
