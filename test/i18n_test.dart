import 'dart:io';
import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:egg_buddy/core/i18n.dart';
import 'package:egg_buddy/features/games/game_content.dart';

/// Every `tr('…')` literal in lib/, unescaped like Dart would.
Set<String> trKeys() {
  final keys = <String>{};
  final call = RegExp(r"""\btr\(\s*'((?:[^'\\]|\\.)*)'""");
  for (final f in Directory('lib').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    for (final m in call.allMatches(f.readAsStringSync())) {
      keys.add(unescape(m.group(1)!));
    }
  }
  return keys;
}

String unescape(String s) => s.replaceAllMapped(
      RegExp(r'\\(u\{[0-9a-fA-F]+\}|u[0-9a-fA-F]{4}|.)'),
      (m) {
        final e = m.group(1)!;
        if (e.startsWith('u')) {
          final hex = e.replaceAll(RegExp(r'[u{}]'), '');
          return String.fromCharCode(int.parse(hex, radix: 16));
        }
        return switch (e) { 'n' => '\n', 't' => '\t', _ => e };
      },
    );

Set<String> placeholders(String s) =>
    {for (final m in RegExp(r'\{(\w+)\}').allMatches(s)) m.group(1)!};

void main() {
  final keys = trKeys();

  test('tr() gets one plain literal (no joined strings)', () {
    final joined = RegExp(r"""\btr\(\s*'(?:[^'\\]|\\.)*'\s*'""");
    final bad = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart') && joined.hasMatch(f.readAsStringSync())) f.path,
    ];
    expect(bad, isEmpty);
  });

  test('tr() is used across the app', () {
    expect(keys.length, greaterThan(100));
  });

  for (final lang in [AppLanguage.th]) {
    group(lang.label, () {
      final table = translations[lang]!;

      test('every text has a translation', () {
        final missing = keys.where((k) => !table.containsKey(k)).toList()..sort();
        expect(missing, isEmpty,
            reason: 'Missing ${missing.length} ${lang.name} translations '
                '(run UPDATE_I18N_KEYS=1 flutter test test/i18n_test.dart to list them '
                'in tool/i18n_missing_${lang.name}.txt)');
      });

      test('placeholders match the English', () {
        final wrong = [
          for (final e in table.entries)
            if (!setEquals(placeholders(e.key), placeholders(e.value))) e.key,
        ];
        expect(wrong, isEmpty);
      });

      test('no left-over entries', () {
        final stale = table.keys.where((k) => !keys.contains(k)).toList();
        expect(stale, isEmpty, reason: 'Not used by any tr() any more');
      });
    });
  }

  test('tr() fills placeholders and falls back to English', () {
    appLanguage = AppLanguage.en;
    expect(tr('Word {n} of {total}', {'n': 2, 'total': 7}), 'Word 2 of 7');
    appLanguage = AppLanguage.th;
    expect(tr('No such text anywhere'), 'No such text anywhere');
    appLanguage = AppLanguage.en;
  });

  test('Thai word scramble tiles', () {
    expect(letterUnits('กระต่าย'), ['ก', 'ร', 'ะ', 'ต่', 'า', 'ย']);
    expect(letterUnits('ผีเสื้อ'), ['ผี', 'เ', 'สื้', 'อ']);
    expect(letterUnits('LANTERN').length, 7);
  });

  test('every language has full game content', () {
    final en = GameContent.of(AppLanguage.en);
    for (final lang in [AppLanguage.th]) {
      final c = GameContent.of(lang);
      expect(identical(c, en), isFalse, reason: '${lang.name} content not written yet');
      expect(c.groups.keys.toSet(), en.groups.keys.toSet());
      expect(c.pairGroups.keys.toSet(), en.pairGroups.keys.toSet());
      expect(c.weekdays, hasLength(7));
      expect(c.months, hasLength(12));
      expect(c.orderLetters, hasLength(10));
      for (final d in en.quiz.keys) {
        expect(c.quiz[d]!.length, greaterThanOrEqualTo(en.quiz[d]!.length));
        expect(c.sayings[d]!.length, greaterThanOrEqualTo(en.sayings[d]!.length));
        expect(c.opposites[d]!.length, greaterThanOrEqualTo(en.opposites[d]!.length));
        expect(c.scrambleWords[d]!.length,
            greaterThanOrEqualTo(en.scrambleWords[d]!.length));
      }
    }
  });

  if (Platform.environment['UPDATE_I18N_KEYS'] == '1') {
    test('write missing keys', () {
      for (final lang in [AppLanguage.th]) {
        final missing = keys.where((k) => !translations[lang]!.containsKey(k)).toList()
          ..sort();
        File('tool/i18n_missing_${lang.name}.txt').writeAsStringSync(
            missing.map((k) => k.replaceAll('\n', r'\n')).join('\n'));
      }
    });
  }
}
