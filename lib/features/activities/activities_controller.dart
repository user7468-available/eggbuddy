import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../data/event_logger.dart';
import '../../data/models/activity.dart';
import '../../data/models/detection_event.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';
import '../log/log_controller.dart';
import 'activity_planner.dart';
import 'gemini_client.dart';

/// Today's suggested activities. Uses Gemini when a key is set and the
/// network works; otherwise (or on any error) the offline bank.
/// AI plans are cached per user + part of day to save the free quota.
class ActivitiesController extends AsyncNotifier<ActivityPlan> {
  final _planner = ActivityPlanner();

  /// One cached plan per language, so switching language never shows an
  /// AI plan written in the old one.
  String _cacheKey(String userId) => appLanguage == AppLanguage.en
      ? 'plan_cache_$userId'
      : 'plan_cache_${userId}_${appLanguage.name}';

  @override
  Future<ActivityPlan> build() {
    // Re-plan when a different user signs in.
    ref.watch(authControllerProvider.select((s) => s.value?.id));
    // ...and when the language changes, so the picks are in the new one.
    ref.watch(languageProvider);
    return _load(force: false);
  }

  Future<void> refresh() async {
    state = const AsyncLoading<ActivityPlan>();
    state = await AsyncValue.guard(() => _load(force: true));
  }

  Future<ActivityPlan> _load({required bool force}) async {
    final user = ref.read(authControllerProvider).value;
    final name = user?.displayName ?? tr('friend');
    final now = DateTime.now();
    final history = await _history(user?.id);
    final prefs = ref.read(sharedPreferencesProvider);

    // Cached plan for this part of the day?
    if (!force && user != null) {
      final raw = prefs.getString(_cacheKey(user.id));
      if (raw != null) {
        try {
          final cached = ActivityPlan.tryFromJson(jsonDecode(raw));
          if (cached != null &&
              cached.dayPart == dayPartOf(now).name &&
              _sameDay(cached.createdAt, now)) {
            return cached;
          }
        } catch (_) {}
      }
    }

    final gemini = ref.read(geminiClientProvider);
    if (gemini == null) {
      return _planner.offlinePlan(
        now: now, name: name, history: history,
        notice: kIsWeb
            ? tr('Built-in picks (AI suggestions are in the Android app)')
            : tr('Offline picks (no Gemini key set)'),
      );
    }

    try {
      final text = await gemini.generate(
        _planner.buildPrompt(now: now, name: name, history: history),
        json: true,
      );
      final plan = ActivityPlanner.parseAiPlan(text, now);
      if (plan == null) {
        throw GeminiException(tr('The AI answer could not be used'));
      }
      // Fill any missing kind from the offline bank.
      final have = plan.activities.map((a) => a.kind).toSet();
      final filled = [
        ...plan.activities,
        for (final k in kindsFor(dayPartOf(now)))
          if (!have.contains(k)) _planner.pickOffline(k, history, dayPartOf(now)),
      ];
      final full = ActivityPlan(
        greeting: plan.greeting,
        activities: filled,
        source: ActivitySource.ai,
        createdAt: now,
        dayPart: plan.dayPart,
      );
      if (user != null) {
        await prefs.setString(_cacheKey(user.id), jsonEncode(full.toJson()));
      }
      return full;
    } on GeminiException catch (e) {
      debugPrint('Gemini: $e');
      return _planner.offlinePlan(
        now: now, name: name, history: history,
        notice: tr('{reason} — using offline picks', {'reason': e.userMessage}),
      );
    } catch (e) {
      debugPrint('Gemini unexpected: $e');
      return _planner.offlinePlan(
        now: now, name: name, history: history,
        notice: tr('AI unavailable — using offline picks'),
      );
    }
  }

  Future<HistorySummary> _history(String? userId) async {
    if (userId == null) return const HistorySummary();
    final records = await ref.read(activityRepositoryProvider).recent(userId);
    final now = DateTime.now();
    final events = await ref.read(eventRepositoryProvider).between(
        userId, now.subtract(const Duration(days: 7)), now.add(const Duration(minutes: 1)));
    final s = LogSummary(events);
    return HistorySummary.from(records, topMood: s.topMood, exerciseReps: s.reps);
  }

  /// A single extra activity of [kind] from the offline bank.
  Future<Activity> another(ActivityKind kind) async {
    final user = ref.read(authControllerProvider).value;
    final history = await _history(user?.id);
    return _planner.pickOffline(kind, history, dayPartOf(DateTime.now()));
  }

  Future<void> recordResult(Activity a, {required bool completed, int? score}) async {
    final user = ref.read(authControllerProvider).value;
    if (user == null) return;
    await ref.read(activityRepositoryProvider).add(
          user.id,
          ActivityRecord(
            kind: a.kind,
            title: a.title,
            source: a.source,
            completed: completed,
            score: score,
            createdAt: DateTime.now(),
          ),
        );
    if (completed) {
      await ref.read(eventLoggerProvider).log(
            EventType.activity,
            // Stored text: the kind stays in English (the log translates it).
            '${a.kind.label}: ${a.title}',
            confidence: score != null ? score / 100 : 1,
            meta: {'kind': a.kind.name, 'score': score, 'source': a.source.name},
          );
    }
  }

  /// Optional friendly AI reply to a typed answer; null if offline.
  Future<String?> chatReply(String question, String answer) async {
    final gemini = ref.read(geminiClientProvider);
    if (gemini == null || answer.trim().isEmpty) return null;
    final name = ref.read(authControllerProvider).value?.displayName ?? tr('friend');
    try {
      final reply = await gemini.generate(
        'You are EggBuddy, a warm companion robot for an older adult named $name. '
        'You asked: "$question". They answered: "${answer.trim()}". '
        'Reply in 1-2 short, kind sentences, and you may ask one gentle follow-up question. '
        'No medical advice. Plain text only. Reply in ${aiLanguageName()}.',
        temperature: 0.8,
      );
      return reply.trim();
    } catch (e) {
      debugPrint('chatReply: $e');
      return null;
    }
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

final activitiesProvider =
    AsyncNotifierProvider<ActivitiesController, ActivityPlan>(ActivitiesController.new);
