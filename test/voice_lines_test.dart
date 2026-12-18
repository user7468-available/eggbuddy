// Builds tool/voice_lines.json: every short part the narrator may say,
// for tool/record_voice.py to record once with ElevenLabs.
//
// Update it after changing spoken text or game content:
//   UPDATE_VOICE_LINES=1 flutter test test/voice_lines_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:egg_buddy/core/speech.dart';
import 'package:egg_buddy/core/voice_clips.dart';
import 'package:egg_buddy/features/activities/offline_bank.dart';
import 'package:egg_buddy/features/games/game_content.dart';
import 'package:egg_buddy/features/games/game_generator.dart';
import 'package:egg_buddy/features/games/game_models.dart';
import 'package:egg_buddy/features/vision/pose_logic.dart';

const _file = 'tool/voice_lines.json';

/// Everything the app says that does not depend on the moment (numbers
/// from math are left to the phone voice). In priority order: the most
/// heard lines first, so a short recording budget covers them.
List<String> utterances() {
  final out = <String>[];
  void say(String s) => out.add(s);

  // App-wide and game results.
  say(narratorTestLine);
  for (final s in [
    'Perfect! Three stars!',
    'Great job! Two stars.',
    'Well done! You passed this level.',
    'Good try! Let\'s have another go.',
    'Correct!',
    'Not quite.',
    'Not quite. Try again.',
    'Your turn.',
    'Now tap the words you remember.',
    'All done. Well done!',
    'Are you okay? Tap I am OK if you are fine.',
    'Tap two cards to turn them over.',
  ]) {
    say(s);
  }

  // Tap in order: 1-20 and A-J.
  final labels = [for (var i = 1; i <= 20; i++) '$i', for (var i = 0; i < 10; i++) String.fromCharCode(65 + i)];
  for (final l in labels) {
    say('Tap $l');
    say(l);
    say('Not that one. Look for $l.');
    say('Look for $l. It is glowing.');
    say('The tiles moved! Now find $l.');
  }

  // Colour sequence and Match pairs.
  for (final c in ['Red', 'Blue', 'Green', 'Yellow']) {
    say(c);
  }
  for (var n = 3; n <= 12; n++) {
    say('Find the $n pairs. Tap two cards to turn them over.');
  }
  for (final g in GameContent.pairGroups.values) {
    for (final c in g) {
      say(c.name);
    }
  }

  // Multiple-choice games: every question and every choice, from the real
  // generator with many seeds (math and number patterns are skipped).
  final choices = <String>{};
  const games = [GameId.quiz, GameId.saying, GameId.opposites, GameId.oddOneOut, GameId.scramble];
  for (var seed = 0; seed < 60; seed++) {
    final gen = GameGenerator(random: Random(seed));
    for (final game in games) {
      for (final d in Difficulty.values) {
        for (final r in gen.choiceRounds(game, d, levelsPerDifficulty)) {
          final prompt = game == GameId.scramble ? r.prompt.split('\n').first : r.prompt;
          say(prompt.replaceAll('\n', ' '));
          choices.addAll(r.choices);
        }
      }
    }
  }
  for (final c in choices) {
    say('Is it $c?');
    say('or $c?');
    say('The answer is $c.');
  }

  // Word scramble, typing version.
  for (var n = 3; n <= 12; n++) {
    say('Type the word hidden in these $n letters.');
  }
  for (var i = 0; i < 26; i++) {
    say('The next letter is ${String.fromCharCode(65 + i)}.');
  }
  for (final w in {for (final l in GameContent.scrambleWords.values) ...l}) {
    say('Correct! The word is $w.');
    say('Not quite. The word was $w.');
  }

  // Memory words (game and activity).
  say('Remember these words:');
  for (final w in GameContent.memoryWords) {
    say(w);
  }
  for (final a in OfflineBank.memory) {
    for (final w in [...a.words, ...a.distractors]) {
      say(w);
    }
  }

  // Talk and exercise activities, exercise coach, robot gestures.
  for (final a in [...OfflineBank.questions, ...OfflineBank.exercises]) {
    if (a.prompt.isNotEmpty) say(a.prompt);
    for (final s in a.steps) {
      say(s.text);
    }
  }
  for (final s in [
    'Step back so I can see your legs',
    'Bend your knees a little more',
    'Good! Try to keep your chest up',
    'Great rep!',
    'Keep your chest up',
    'Face me so I can see your arms',
    'Nice! Try to straighten your arms',
    'Nice! Lift both arms together',
    'Great reach!',
    'Arms down — and up again',
  ]) {
    say(s);
  }
  for (var n = 1; n <= 30; n++) {
    say('$n');
  }
  for (final g in RobotGesture.values) {
    say(g.action);
  }
  return out;
}

/// Unique parts, first use wins (keeps the priority order).
List<Map<String, String>> buildLines() {
  final seen = <String>{};
  final lines = <Map<String, String>>[];
  for (final u in utterances()) {
    for (final p in voiceParts(u)) {
      final id = voiceId(p);
      // A short choice like "Duck?" is recorded flat, so it fits after
      // "Is it", "or" and "The answer is" alike.
      final text = p.split(' ').length <= 3 ? p.replaceAll(RegExp(r'\?$'), '') : p;
      if (seen.add(id)) lines.add({'id': id, 'text': text});
    }
  }
  return lines;
}

String encode(List<Map<String, String>> lines) =>
    '${const JsonEncoder.withIndent('  ').convert(lines)}\n';

void main() {
  test('the recorded voice is used only once every line is recorded', () {
    const half = VoiceLibrary(total: 2, clips: {
      NarratorGender.female: {'a'},
      NarratorGender.male: {'a', 'b'},
    });
    expect(half.complete(NarratorGender.female), isFalse);
    expect(half.complete(NarratorGender.male), isTrue);
    expect(VoiceLibrary.empty.complete(NarratorGender.female), isFalse);
  });

  test('voice parts split sentences, lists and choices', () {
    expect(voiceParts('Not quite. The answer is Cow.'), ['Not quite.', 'The answer is', 'Cow.']);
    expect(voiceParts('Which animal says "moo"? Is it Cow, or Cat, or Duck?'),
        ['Which animal says "moo"?', 'Is it', 'Cow', 'or', 'Cat', 'or', 'Duck?']);
    expect(voiceParts('Look for 12. It is glowing.'), ['Look for', '12.', 'It is glowing.']);
    expect(voiceParts('Tap two cards to turn them over.'), ['Tap two cards to turn them over.']);
    expect(voiceParts('Remember these words: Apple, Bread'),
        ['Remember these words:', 'Apple', 'Bread']);
    expect(voiceParts('Finish the saying: "Better late than …" Is it never, or early?'),
        ['Finish the saying:', '"Better late than ..."', 'Is it', 'never', 'or', 'early?']);
    expect(voiceKey('Correct!'), voiceKey('correct'));
    expect(voiceId('Duck?'), voiceId('Duck'));
  });

  test('a line plays recorded only when every part is recorded', () {
    final lib = VoiceLibrary(clips: {
      NarratorGender.female: {voiceId('Correct!'), voiceId('Not quite.')},
    });
    expect(lib.assetsFor('Correct!', NarratorGender.female),
        ['voice/female/${voiceId('Correct!')}.mp3']);
    expect(lib.assetsFor('Not quite. The answer is 7.', NarratorGender.female), isNull);
    expect(lib.assetsFor('Correct!', NarratorGender.male), isNull);
    expect(VoiceLibrary.parse('{"female":["a"],"total":3}').recorded(NarratorGender.female), 1);
  });

  test('phone voice is picked by gender', () {
    final voices = [
      {'name': 'en-us-x-sfg-local', 'locale': 'en-US'},
      {'name': 'en-us-x-iom-local', 'locale': 'en-US'},
      {'name': 'Thai', 'locale': 'th-TH', 'gender': 'male'},
    ];
    expect(pickPhoneVoice(voices, NarratorGender.female)!['name'], 'en-us-x-sfg-local');
    expect(pickPhoneVoice(voices, NarratorGender.male)!['name'], 'en-us-x-iom-local');
    expect(pickPhoneVoice([voices[2]], NarratorGender.male), isNull);
  });

  test('tool/voice_lines.json is up to date', () {
    final want = encode(buildLines());
    final f = File(_file);
    if (Platform.environment['UPDATE_VOICE_LINES'] == '1') {
      f.writeAsStringSync(want);
    }
    expect(f.existsSync(), isTrue, reason: 'run: UPDATE_VOICE_LINES=1 flutter test $_file');
    expect(f.readAsStringSync(), want,
        reason: 'Spoken text changed. Run: UPDATE_VOICE_LINES=1 flutter test test/voice_lines_test.dart');
  });
}
