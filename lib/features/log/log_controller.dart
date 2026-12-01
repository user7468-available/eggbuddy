import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/detection_event.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';

enum LogSpan { day, week }

class LogView {
  const LogView(this.span, this.anchor);
  final LogSpan span;

  /// Midnight of the selected day (day view) or of the week's Monday.
  final DateTime anchor;

  DateTime get start => anchor;
  DateTime get end => span == LogSpan.day
      ? DateTime(anchor.year, anchor.month, anchor.day + 1)
      : DateTime(anchor.year, anchor.month, anchor.day + 7);

  bool get isCurrent {
    final now = DateTime.now();
    return !now.isBefore(start) && now.isBefore(end);
  }
}

DateTime _midnight(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _monday(DateTime d) =>
    _midnight(d).subtract(Duration(days: d.weekday - DateTime.monday));

class LogViewController extends Notifier<LogView> {
  @override
  LogView build() => LogView(LogSpan.day, _midnight(DateTime.now()));

  void setSpan(LogSpan s) {
    final today = DateTime.now();
    state = LogView(s, s == LogSpan.day ? _midnight(today) : _monday(today));
  }

  void shift(int steps) {
    final days = state.span == LogSpan.day ? steps : steps * 7;
    final a = state.anchor;
    state = LogView(state.span, DateTime(a.year, a.month, a.day + days));
  }
}

final logViewProvider =
    NotifierProvider<LogViewController, LogView>(LogViewController.new);

/// Events for the selected range; refreshes automatically on new events.
final logEventsProvider = FutureProvider<List<DetectionEvent>>((ref) async {
  final view = ref.watch(logViewProvider);
  final user = ref.watch(authControllerProvider).value;
  if (user == null) return const [];
  final repo = ref.watch(eventRepositoryProvider);
  final sub = repo.changes.listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return repo.between(user.id, view.start, view.end);
});

/// Summary numbers for a list of events.
class LogSummary {
  LogSummary(List<DetectionEvent> events)
      : reps = events.where((e) => e.type == EventType.exercise).length,
        pats = events.where((e) => e.type == EventType.touch).length,
        falls = events.where((e) => e.type == EventType.fall).length,
        gestures = events.where((e) => e.type == EventType.gesture).length,
        activities = events.where((e) => e.type == EventType.activity).length,
        moods = _count(events
            .where((e) => e.type == EventType.mood)
            .map((e) => e.label));

  final int reps;
  final int pats;
  final int falls;
  final int gestures;
  final int activities;
  final Map<String, int> moods;

  String? get topMood {
    if (moods.isEmpty) return null;
    return (moods.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
  }

  static Map<String, int> _count(Iterable<String> xs) {
    final m = <String, int>{};
    for (final x in xs) {
      m[x] = (m[x] ?? 0) + 1;
    }
    return m;
  }
}

/// Buckets events per hour (day view, 24 buckets) or per day (week view,
/// 7 buckets) and per type, for the stacked bar chart.
List<Map<EventType, int>> bucketEvents(List<DetectionEvent> events, LogView view) {
  final n = view.span == LogSpan.day ? 24 : 7;
  final buckets = List.generate(n, (_) => <EventType, int>{});
  for (final e in events) {
    final i = view.span == LogSpan.day
        ? e.createdAt.hour
        : (DateTime(e.createdAt.year, e.createdAt.month, e.createdAt.day)
                    .difference(view.start)
                    .inHours /
                24)
            .round(); // round: safe across daylight-saving changes
    if (i < 0 || i >= n) continue;
    buckets[i][e.type] = (buckets[i][e.type] ?? 0) + 1;
  }
  return buckets;
}
