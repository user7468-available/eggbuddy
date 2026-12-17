import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import 'game_models.dart';

/// What the result screen should offer after a level.
enum GameSuggestion { none, tryEasier, tryHarder }

/// Stars per level plus a few streak counters, per user.
/// Stored as JSON in shared preferences, so it works on Android, iOS and web
/// without a database migration.
@immutable
class GameProgress {
  const GameProgress({
    this.stars = const {},
    this.failStreak = const {},
    this.perfectStreak = const {},
    this.lastDifficulty = const {},
    this.lastGame,
  });

  /// "quiz.easy.3" -> best stars (0-3).
  final Map<String, int> stars;

  /// "quiz.easy" -> levels in a row finished with 0 stars.
  final Map<String, int> failStreak;

  /// "quiz.easy" -> levels in a row finished with 3 stars.
  final Map<String, int> perfectStreak;

  /// "quiz" -> difficulty last chosen.
  final Map<String, Difficulty> lastDifficulty;

  /// Most recently played game (for "Continue" on the Play page).
  final GameId? lastGame;

  static String levelKey(GameId g, Difficulty d, int level) => '${g.name}.${d.name}.$level';
  static String trackKey(GameId g, Difficulty d) => '${g.name}.${d.name}';

  int starsFor(GameId g, Difficulty d, int level) => stars[levelKey(g, d, level)] ?? 0;

  /// Level 1 is always open; others need at least 1 star on the level before.
  bool isUnlocked(GameId g, Difficulty d, int level) =>
      level <= 1 || starsFor(g, d, level - 1) >= 1;

  /// Easy, Medium and Hard are always open; Expert opens once the last
  /// Hard level has at least 1 star.
  bool isDifficultyUnlocked(GameId g, Difficulty d) =>
      d != Difficulty.expert ||
      starsFor(g, Difficulty.hard, levelsPerDifficulty) >= 1;

  /// The level to play next: the first level not yet passed (0 stars),
  /// or the last level once all are passed.
  int currentLevel(GameId g, Difficulty d) {
    for (var l = 1; l <= levelsPerDifficulty; l++) {
      if (starsFor(g, d, l) == 0) return l;
    }
    return levelsPerDifficulty;
  }

  int totalStars(GameId g, Difficulty d) {
    var t = 0;
    for (var l = 1; l <= levelsPerDifficulty; l++) {
      t += starsFor(g, d, l);
    }
    return t;
  }

  Difficulty difficultyFor(GameId g) {
    final d = lastDifficulty[g.name] ?? Difficulty.easy;
    return isDifficultyUnlocked(g, d) ? d : Difficulty.hard;
  }

  /// Records a finished level and returns the new progress plus what to
  /// suggest. Best stars are kept; streaks reset when a suggestion is made
  /// so it is not repeated after every single level.
  (GameProgress, GameSuggestion) record(GameId g, Difficulty d, int level, int newStars) {
    final s = Map.of(stars);
    final lk = levelKey(g, d, level);
    if (newStars > (s[lk] ?? 0)) s[lk] = newStars;

    final tk = trackKey(g, d);
    final fail = Map.of(failStreak);
    final perfect = Map.of(perfectStreak);
    var suggestion = GameSuggestion.none;

    if (newStars == 0) {
      fail[tk] = (fail[tk] ?? 0) + 1;
      perfect[tk] = 0;
      if (fail[tk]! >= 2 && d.easier != null) {
        suggestion = GameSuggestion.tryEasier;
        fail[tk] = 0;
      }
    } else if (newStars == 3) {
      perfect[tk] = (perfect[tk] ?? 0) + 1;
      fail[tk] = 0;
      final harder = d.harder;
      if (perfect[tk]! >= 3 &&
          harder != null &&
          GameProgress(stars: s).isDifficultyUnlocked(g, harder)) {
        suggestion = GameSuggestion.tryHarder;
        perfect[tk] = 0;
      }
    } else {
      fail[tk] = 0;
      perfect[tk] = 0;
    }

    final next = GameProgress(
      stars: s,
      failStreak: fail,
      perfectStreak: perfect,
      lastDifficulty: {...lastDifficulty, g.name: d},
      lastGame: g,
    );
    return (next, suggestion);
  }

  GameProgress withDifficulty(GameId g, Difficulty d) => GameProgress(
        stars: stars,
        failStreak: failStreak,
        perfectStreak: perfectStreak,
        lastDifficulty: {...lastDifficulty, g.name: d},
        lastGame: lastGame,
      );

  Map<String, Object?> toJson() => {
        'stars': stars,
        'fail': failStreak,
        'perfect': perfectStreak,
        'difficulty': lastDifficulty.map((k, v) => MapEntry(k, v.name)),
        'lastGame': lastGame?.name,
      };

  /// Never throws: bad or old data just gives empty progress.
  static GameProgress fromJson(Object? json) {
    if (json is! Map) return const GameProgress();
    Map<String, int> ints(Object? v) {
      if (v is! Map) return {};
      return {
        for (final e in v.entries)
          if (e.key is String && e.value is num) e.key as String: (e.value as num).toInt(),
      };
    }

    final diffs = <String, Difficulty>{};
    final rawD = json['difficulty'];
    if (rawD is Map) {
      for (final e in rawD.entries) {
        final d = Difficulty.tryParse(e.value as String?);
        if (e.key is String && d != null) diffs[e.key as String] = d;
      }
    }
    return GameProgress(
      stars: ints(json['stars']).map((k, v) => MapEntry(k, v.clamp(0, 3))),
      failStreak: ints(json['fail']),
      perfectStreak: ints(json['perfect']),
      lastDifficulty: diffs,
      lastGame: GameId.tryParse(json['lastGame'] as String?),
    );
  }
}

class GameProgressController extends Notifier<GameProgress> {
  String _key() {
    final id = ref.read(authControllerProvider).value?.id ?? 'guest';
    return 'games_progress_$id';
  }

  @override
  GameProgress build() {
    // Reload when a different user signs in.
    ref.watch(authControllerProvider.select((s) => s.value?.id));
    final raw = ref.read(sharedPreferencesProvider).getString(_key());
    if (raw == null) return const GameProgress();
    try {
      return GameProgress.fromJson(jsonDecode(raw));
    } catch (e) {
      debugPrint('Game progress unreadable, starting fresh: $e');
      return const GameProgress();
    }
  }

  Future<GameSuggestion> record(GameId g, Difficulty d, int level, int stars) async {
    final (next, suggestion) = state.record(g, d, level, stars);
    state = next;
    await _save();
    return suggestion;
  }

  Future<void> chooseDifficulty(GameId g, Difficulty d) async {
    state = state.withDifficulty(g, d);
    await _save();
  }

  /// Clears every game's stars, levels and difficulty for this user.
  Future<void> resetAll() async {
    state = const GameProgress();
    try {
      await ref.read(sharedPreferencesProvider).remove(_key());
    } catch (e) {
      debugPrint('Resetting game progress failed: $e');
    }
  }

  Future<void> _save() async {
    try {
      await ref.read(sharedPreferencesProvider).setString(_key(), jsonEncode(state.toJson()));
    } catch (e) {
      debugPrint('Saving game progress failed: $e');
    }
  }
}

final gameProgressProvider =
    NotifierProvider<GameProgressController, GameProgress>(GameProgressController.new);
