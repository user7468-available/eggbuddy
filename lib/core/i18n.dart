import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import 'i18n/strings_th.dart';
import 'i18n/strings_zh.dart';

/// The languages EggBuddy can show and speak.
enum AppLanguage {
  en('English', 'en', 'en-US'),
  th('ไทย', 'th', 'th-TH'),
  zh('中文', 'zh', 'zh-CN');

  const AppLanguage(this.label, this.code, this.ttsLocale);

  /// Shown in Settings in its own language.
  final String label;
  final String code;

  /// Phone text-to-speech language.
  final String ttsLocale;

  Locale get locale => switch (this) {
        AppLanguage.zh => const Locale('zh', 'CN'),
        _ => Locale(code),
      };

  /// The phone's language if EggBuddy has it, else English.
  static AppLanguage fromLocale(Locale? l) => switch (l?.languageCode) {
        'th' => AppLanguage.th,
        'zh' => AppLanguage.zh,
        _ => AppLanguage.en,
      };
}

/// The language in use right now. Plain code (game generators, speech)
/// reads this; widgets rebuild when it changes (see [LanguageController]).
AppLanguage appLanguage = AppLanguage.en;

/// Translation tables, keyed by the English text.
const Map<AppLanguage, Map<String, String>> translations = {
  AppLanguage.th: stringsTh,
  AppLanguage.zh: stringsZh,
};

/// Translates [en] into the current language. Placeholders like `{n}` are
/// filled from [args]; untranslated text falls back to English.
///
/// Always pass a plain string literal as [en]: a test checks that every
/// `tr('…')` in the app has a Thai and a Chinese translation.
String tr(String en, [Map<String, Object?> args = const {}]) {
  var s = appLanguage == AppLanguage.en ? en : (translations[appLanguage]?[en] ?? en);
  for (final e in args.entries) {
    s = s.replaceAll('{${e.key}}', '${e.value}');
  }
  return s;
}

/// Saved language choice. The first time, the phone's language is used.
class LanguageController extends Notifier<AppLanguage> {
  static const _key = 'app_language';

  @override
  AppLanguage build() {
    final saved = ref.watch(sharedPreferencesProvider).getString(_key);
    final lang = AppLanguage.values.firstWhere(
      (l) => l.name == saved,
      orElse: () => AppLanguage.fromLocale(PlatformDispatcher.instance.locale),
    );
    _apply(lang);
    return lang;
  }

  Future<void> set(AppLanguage lang) async {
    if (lang == state) return;
    _apply(lang);
    state = lang;
    await ref.read(sharedPreferencesProvider).setString(_key, lang.name);
    _rebuildEverything();
  }

  static void _apply(AppLanguage lang) {
    appLanguage = lang;
    Intl.defaultLocale = lang == AppLanguage.zh ? 'zh_CN' : lang.code;
    // Month and day names for dates in the log.
    initializeDateFormatting(Intl.defaultLocale);
  }

  /// Text is looked up while building, so every screen rebuilds (keeping
  /// its place and state) after a language change.
  static void _rebuildEverything() {
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(mark);
  }
}

final languageProvider =
    NotifierProvider<LanguageController, AppLanguage>(LanguageController.new);
