import '../../core/i18n.dart';

enum ActivityKind {
  question('Daily question'),
  memory('Memory game'),
  exercise('Guided exercise');

  const ActivityKind(this.label);

  /// English name, kept as is where it is stored.
  final String label;

  /// Name shown to the user, in the current language.
  String get displayName => switch (this) {
        ActivityKind.question => tr('Daily question'),
        ActivityKind.memory => tr('Memory game'),
        ActivityKind.exercise => tr('Guided exercise'),
      };

  static ActivityKind? tryParse(String? s) {
    if (s == null) return null;
    final v = s.toLowerCase().trim();
    for (final k in ActivityKind.values) {
      if (k.name == v) return k;
    }
    return null;
  }
}

enum ActivitySource { ai, offline }

class ExerciseStep {
  const ExerciseStep(this.text, this.seconds);
  final String text;
  final int seconds;

  Map<String, Object?> toJson() => {'text': text, 'seconds': seconds};
}

/// One playable activity. Fields used depend on [kind]:
/// - question: [prompt] (+ optional [hint])
/// - memory:   [words] to remember and [distractors]
/// - exercise: [steps]
class Activity {
  const Activity({
    required this.kind,
    required this.title,
    required this.intro,
    this.prompt = '',
    this.hint,
    this.words = const [],
    this.distractors = const [],
    this.steps = const [],
    this.source = ActivitySource.offline,
  });

  final ActivityKind kind;
  final String title;
  final String intro;
  final String prompt;
  final String? hint;
  final List<String> words;
  final List<String> distractors;
  final List<ExerciseStep> steps;
  final ActivitySource source;

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        'title': title,
        'intro': intro,
        'prompt': prompt,
        'hint': hint,
        'words': words,
        'distractors': distractors,
        'steps': steps.map((s) => s.toJson()).toList(),
        'source': source.name,
      };

  /// Parses and validates an activity (from Gemini or cache). Returns null if
  /// anything required is missing, so bad AI output never reaches the UI.
  static Activity? tryFromJson(Object? json, {ActivitySource? source}) {
    if (json is! Map) return null;
    final kind = ActivityKind.tryParse(json['kind'] as String?);
    final title = _str(json['title']);
    if (kind == null || title == null) return null;
    final intro = _str(json['intro']) ?? '';
    final src = source ??
        (json['source'] == 'ai' ? ActivitySource.ai : ActivitySource.offline);

    switch (kind) {
      case ActivityKind.question:
        final prompt = _str(json['prompt']);
        if (prompt == null) return null;
        return Activity(
            kind: kind, title: title, intro: intro, prompt: prompt,
            hint: _str(json['hint']), source: src);
      case ActivityKind.memory:
        final words = _strList(json['words']);
        final distractors = _strList(json['distractors'])
            .where((d) => !words.contains(d))
            .toList();
        if (words.length < 3 || distractors.length < 2) return null;
        return Activity(
            kind: kind, title: title, intro: intro,
            words: words.take(6).toList(),
            distractors: distractors.take(6).toList(),
            source: src);
      case ActivityKind.exercise:
        final raw = json['steps'];
        if (raw is! List) return null;
        final steps = <ExerciseStep>[];
        for (final s in raw) {
          if (s is! Map) continue;
          final text = _str(s['text']);
          final secs = (s['seconds'] as num?)?.toInt() ?? 20;
          if (text != null) steps.add(ExerciseStep(text, secs.clamp(5, 120)));
        }
        if (steps.length < 2) return null;
        return Activity(
            kind: kind, title: title, intro: intro,
            steps: steps.take(10).toList(), source: src);
    }
  }

  static String? _str(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }

  static List<String> _strList(Object? v) {
    if (v is! List) return const [];
    return v.whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().toList();
  }
}

/// A set of activities suggested for the current part of the day.
class ActivityPlan {
  const ActivityPlan({
    required this.greeting,
    required this.activities,
    required this.source,
    required this.createdAt,
    required this.dayPart,
    this.notice,
  });

  final String greeting;
  final List<Activity> activities;
  final ActivitySource source;
  final DateTime createdAt;
  final String dayPart;

  /// Shown when AI was unavailable (e.g. "No internet — using offline picks").
  final String? notice;

  Map<String, Object?> toJson() => {
        'greeting': greeting,
        'activities': activities.map((a) => a.toJson()).toList(),
        'source': source.name,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'dayPart': dayPart,
      };

  static ActivityPlan? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final list = json['activities'];
    if (list is! List) return null;
    final acts = list.map((a) => Activity.tryFromJson(a)).whereType<Activity>().toList();
    if (acts.isEmpty) return null;
    return ActivityPlan(
      greeting: (json['greeting'] as String?) ?? tr('Hello!'),
      activities: acts,
      source: json['source'] == 'ai' ? ActivitySource.ai : ActivitySource.offline,
      createdAt: DateTime.fromMillisecondsSinceEpoch((json['createdAt'] as num?)?.toInt() ?? 0),
      dayPart: (json['dayPart'] as String?) ?? '',
    );
  }
}

/// A finished (or skipped) activity, kept so the AI can vary suggestions.
class ActivityRecord {
  const ActivityRecord({
    this.id,
    required this.kind,
    required this.title,
    required this.source,
    required this.completed,
    this.score,
    required this.createdAt,
  });

  final int? id;
  final ActivityKind kind;
  final String title;
  final ActivitySource source;
  final bool completed;

  /// Memory game: percent correct. Others: null.
  final int? score;
  final DateTime createdAt;
}
