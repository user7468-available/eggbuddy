import 'dart:convert';
import 'dart:math';

import '../../core/i18n.dart';
import '../../data/models/activity.dart';
import 'offline_bank.dart';

enum DayPart { morning, afternoon, evening, night }

DayPart dayPartOf(DateTime t) {
  final h = t.hour;
  if (h >= 5 && h < 12) return DayPart.morning;
  if (h >= 12 && h < 17) return DayPart.afternoon;
  if (h >= 17 && h < 21) return DayPart.evening;
  return DayPart.night;
}

/// The order of activity kinds suggested for each part of the day.
/// Morning: get moving. Afternoon: brain games. Evening/night: calm.
List<ActivityKind> kindsFor(DayPart p) => switch (p) {
      DayPart.morning => [ActivityKind.exercise, ActivityKind.question, ActivityKind.memory],
      DayPart.afternoon => [ActivityKind.memory, ActivityKind.question, ActivityKind.exercise],
      DayPart.evening => [ActivityKind.question, ActivityKind.memory, ActivityKind.exercise],
      DayPart.night => [ActivityKind.question, ActivityKind.exercise, ActivityKind.memory],
    };

/// The language the AI should write in (the one chosen in Settings).
String aiLanguageName() => switch (appLanguage) {
      AppLanguage.en => 'English',
      AppLanguage.th => 'Thai',
    };

/// Short summary of the user's recent history used for planning.
class HistorySummary {
  const HistorySummary({
    this.recentTitles = const [],
    this.kindCounts = const {},
    this.avgMemoryScore,
    this.topMood,
    this.exerciseRepsThisWeek = 0,
  });

  final List<String> recentTitles;
  final Map<ActivityKind, int> kindCounts;
  final int? avgMemoryScore;
  final String? topMood;
  final int exerciseRepsThisWeek;

  factory HistorySummary.from(List<ActivityRecord> records,
      {String? topMood, int exerciseReps = 0}) {
    final counts = <ActivityKind, int>{};
    for (final r in records.where((r) => r.completed)) {
      counts[r.kind] = (counts[r.kind] ?? 0) + 1;
    }
    final scores = records
        .where((r) => r.kind == ActivityKind.memory && r.score != null)
        .map((r) => r.score!)
        .toList();
    return HistorySummary(
      recentTitles: records.map((r) => r.title).take(15).toList(),
      kindCounts: counts,
      avgMemoryScore:
          scores.isEmpty ? null : (scores.reduce((a, b) => a + b) / scores.length).round(),
      topMood: topMood,
      exerciseRepsThisWeek: exerciseReps,
    );
  }
}

class ActivityPlanner {
  ActivityPlanner({Random? random}) : _random = random ?? Random();
  final Random _random;

  static String greetingFor(DayPart p, String name) => switch (p) {
        DayPart.morning => tr('Good morning, {name}! Let\'s start the day gently.', {'name': name}),
        DayPart.afternoon => tr('Good afternoon, {name}! Time for a little brain fun.', {'name': name}),
        DayPart.evening => tr('Good evening, {name}! Let\'s relax together.', {'name': name}),
        DayPart.night => tr('It\'s late, {name}. Something calm before bed?', {'name': name}),
      };

  /// Offline plan: one activity per kind, in time-of-day order, avoiding
  /// recently played titles. Memory sets get longer if the user scores well.
  ActivityPlan offlinePlan({
    required DateTime now,
    required String name,
    required HistorySummary history,
    String? notice,
  }) {
    final part = dayPartOf(now);
    final picks = <Activity>[];
    for (final kind in kindsFor(part)) {
      picks.add(pickOffline(kind, history, part));
    }
    return ActivityPlan(
      greeting: greetingFor(part, name),
      activities: picks,
      source: ActivitySource.offline,
      createdAt: now,
      dayPart: part.name,
      notice: notice,
    );
  }

  Activity pickOffline(ActivityKind kind, HistorySummary history, [DayPart? part]) {
    var pool = OfflineBank.byKind(kind)
        .where((a) => !history.recentTitles.contains(a.title))
        .toList();
    if (pool.isEmpty) pool = List.of(OfflineBank.byKind(kind));

    if (kind == ActivityKind.exercise && part != null) {
      final calm = {tr('Calm breathing'), tr('Evening stretch'), tr('Happy hands')};
      final preferCalm = part == DayPart.evening || part == DayPart.night;
      final preferred = pool.where((a) => calm.contains(a.title) == preferCalm).toList();
      if (preferred.isNotEmpty) pool = preferred;
    }
    if (kind == ActivityKind.memory && (history.avgMemoryScore ?? 0) >= 80) {
      final harder = pool.where((a) => a.words.length >= 5).toList();
      if (harder.isNotEmpty) pool = harder;
    }
    return pool[_random.nextInt(pool.length)];
  }

  /// Prompt for Gemini. Asks for strict JSON that [parseAiPlan] can validate.
  String buildPrompt({
    required DateTime now,
    required String name,
    required HistorySummary history,
  }) {
    final part = dayPartOf(now);
    final kinds = kindsFor(part).map((k) => k.name).join(', ');
    final counts = history.kindCounts.entries.map((e) => '${e.key.name}: ${e.value}').join(', ');
    return '''
You are EggBuddy, a warm, patient companion robot for an older adult named $name.
It is ${part.name} (local time ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}).

Plan exactly 3 short activities, in this order of kinds: $kinds.

About the user:
- Recently played (avoid repeating these): ${history.recentTitles.isEmpty ? 'none yet' : history.recentTitles.join('; ')}
- Completed so far by kind: ${counts.isEmpty ? 'none yet' : counts}
- Average memory game score: ${history.avgMemoryScore == null ? 'unknown' : '${history.avgMemoryScore}%'} (if above 80, use 5-6 words; otherwise 3-4)
- Most common mood this week: ${history.topMood ?? 'unknown'}
- Exercise reps this week: ${history.exerciseRepsThisWeek}

Rules:
- Simple, friendly ${aiLanguageName()}, short sentences, no medical advice.
- Write every text value (greeting, title, intro, prompt, hint, words, distractors, step text) in ${aiLanguageName()}. Keep the JSON keys and the "kind" values in English.
- Exercises must be safe and gentle, done sitting in a chair or holding a chair; 4-6 steps, 10-45 seconds each. Morning = energising, evening/night = calming.
- Questions: one open, positive question (reminiscence, daily life or gentle brain teaser). Never about illness or loss.
- Memory: common, concrete, easy-to-picture words. Distractors must be different from the words.
- Titles max 4 words.

Reply with JSON only, no markdown, in this exact shape:
{"greeting": "one short warm sentence for $name",
 "activities": [
  {"kind": "question", "title": "...", "intro": "...", "prompt": "...", "hint": "..."},
  {"kind": "memory", "title": "...", "intro": "...", "words": ["..."], "distractors": ["...", "...", "...", "..."]},
  {"kind": "exercise", "title": "...", "intro": "...", "steps": [{"text": "...", "seconds": 20}]}
 ]}
''';
  }

  /// Validates Gemini's reply. Returns null if unusable.
  static ActivityPlan? parseAiPlan(String text, DateTime now) {
    final cleaned = _stripFences(text);
    Object? json;
    try {
      json = jsonDecode(cleaned);
    } on FormatException {
      return null;
    }
    if (json is! Map) return null;
    final list = json['activities'];
    if (list is! List) return null;
    final acts = list
        .map((a) => Activity.tryFromJson(a, source: ActivitySource.ai))
        .whereType<Activity>()
        .toList();
    if (acts.isEmpty) return null;
    final greeting = json['greeting'];
    return ActivityPlan(
      greeting: greeting is String && greeting.trim().isNotEmpty ? greeting.trim() : tr('Hello!'),
      activities: acts,
      source: ActivitySource.ai,
      createdAt: now,
      dayPart: dayPartOf(now).name,
    );
  }

  static String _stripFences(String s) {
    var t = s.trim();
    if (t.startsWith('```')) {
      t = t.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '');
      t = t.replaceFirst(RegExp(r'```\s*$'), '');
    }
    final start = t.indexOf('{');
    final end = t.lastIndexOf('}');
    if (start >= 0 && end > start) t = t.substring(start, end + 1);
    return t;
  }
}
