import 'dart:convert';
import 'dart:math';

import 'package:egg_buddy/data/models/activity.dart';
import 'package:egg_buddy/features/activities/activity_planner.dart';
import 'package:egg_buddy/features/activities/offline_bank.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final planner = ActivityPlanner(random: Random(1));

  test('day parts', () {
    expect(dayPartOf(DateTime(2026, 12, 1, 8)), DayPart.morning);
    expect(dayPartOf(DateTime(2026, 12, 1, 14)), DayPart.afternoon);
    expect(dayPartOf(DateTime(2026, 12, 1, 19)), DayPart.evening);
    expect(dayPartOf(DateTime(2026, 12, 1, 23)), DayPart.night);
    expect(dayPartOf(DateTime(2026, 12, 1, 3)), DayPart.night);
  });

  test('offline bank entries are all valid', () {
    for (final k in ActivityKind.values) {
      final list = OfflineBank.byKind(k);
      expect(list, isNotEmpty);
      for (final a in list) {
        expect(Activity.tryFromJson(a.toJson()), isNotNull, reason: a.title);
      }
    }
    expect(OfflineBank.questions.length, greaterThanOrEqualTo(25));
  });

  test('offline plan follows time of day and avoids recent titles', () {
    final morning = planner.offlinePlan(
      now: DateTime(2026, 12, 1, 8),
      name: 'Somchai',
      history: const HistorySummary(),
    );
    expect(morning.activities.map((a) => a.kind).toList(),
        [ActivityKind.exercise, ActivityKind.question, ActivityKind.memory]);
    expect(morning.greeting, contains('Somchai'));

    final recent = OfflineBank.questions.skip(1).map((a) => a.title).toList();
    final plan = planner.offlinePlan(
      now: DateTime(2026, 12, 1, 19),
      name: 'A',
      history: HistorySummary(recentTitles: recent),
    );
    final q = plan.activities.firstWhere((a) => a.kind == ActivityKind.question);
    expect(q.title, OfflineBank.questions.first.title);
    final ex = plan.activities.firstWhere((a) => a.kind == ActivityKind.exercise);
    expect({'Calm breathing', 'Evening stretch', 'Happy hands'}, contains(ex.title));
  });

  test('parses a good AI reply, even inside code fences', () {
    final reply = '```json\n${jsonEncode({
      'greeting': 'Hello Somchai!',
      'activities': [
        {'kind': 'question', 'title': 'Rainy days', 'intro': 'Hi', 'prompt': 'What do you do on rainy days?'},
        {'kind': 'memory', 'title': 'Fruit', 'intro': 'Hi', 'words': ['Mango', 'Lime', 'Plum'], 'distractors': ['Bread', 'Shoe', 'Mango']},
        {'kind': 'exercise', 'title': 'Stretch', 'intro': 'Hi', 'steps': [
          {'text': 'Sit tall', 'seconds': 10},
          {'text': 'Roll shoulders', 'seconds': 500},
        ]},
      ],
    })}\n```';
    final plan = ActivityPlanner.parseAiPlan(reply, DateTime(2026, 12, 1, 9))!;
    expect(plan.source, ActivitySource.ai);
    expect(plan.activities.length, 3);
    final mem = plan.activities[1];
    expect(mem.distractors, ['Bread', 'Shoe']); // duplicate of a word removed
    expect(plan.activities[2].steps[1].seconds, 120); // clamped
  });

  test('rejects broken AI replies', () {
    expect(ActivityPlanner.parseAiPlan('sorry, I cannot', DateTime.now()), isNull);
    expect(ActivityPlanner.parseAiPlan('{"activities": [{"kind": "dance"}]}', DateTime.now()), isNull);
    expect(ActivityPlanner.parseAiPlan('{"activities": []}', DateTime.now()), isNull);
  });

  test('prompt mentions history and asks for JSON', () {
    final p = planner.buildPrompt(
      now: DateTime(2026, 12, 1, 15),
      name: 'Malee',
      history: const HistorySummary(recentTitles: ['First home'], avgMemoryScore: 90, topMood: 'Happy'),
    );
    expect(p, contains('Malee'));
    expect(p, contains('First home'));
    expect(p, contains('90%'));
    expect(p, contains('JSON'));
    expect(p, contains('memory, question, exercise'));
  });

  test('plan json round trip', () {
    final plan = planner.offlinePlan(
        now: DateTime(2026, 12, 1, 10), name: 'B', history: const HistorySummary());
    final back = ActivityPlan.tryFromJson(jsonDecode(jsonEncode(plan.toJson())))!;
    expect(back.activities.length, plan.activities.length);
    expect(back.dayPart, 'morning');
  });
}
