import 'package:egg_buddy/data/models/detection_event.dart';
import 'package:egg_buddy/features/log/log_controller.dart';
import 'package:flutter_test/flutter_test.dart';

DetectionEvent ev(EventType t, DateTime at, [String label = 'x']) => DetectionEvent(
      type: t,
      label: label,
      confidence: 0.9,
      source: EventSource.app,
      createdAt: at,
    );

void main() {
  final monday = DateTime(2026, 11, 30);

  test('day buckets by hour', () {
    final view = LogView(LogSpan.day, monday);
    final b = bucketEvents([
      ev(EventType.exercise, DateTime(2026, 11, 30, 9, 5)),
      ev(EventType.exercise, DateTime(2026, 11, 30, 9, 40)),
      ev(EventType.touch, DateTime(2026, 11, 30, 23, 59)),
    ], view);
    expect(b.length, 24);
    expect(b[9][EventType.exercise], 2);
    expect(b[23][EventType.touch], 1);
  });

  test('week buckets by day', () {
    final view = LogView(LogSpan.week, monday);
    expect(view.end, DateTime(2026, 12, 7));
    final b = bucketEvents([
      ev(EventType.mood, DateTime(2026, 11, 30, 8)),
      ev(EventType.mood, DateTime(2026, 12, 6, 20)),
    ], view);
    expect(b.length, 7);
    expect(b[0][EventType.mood], 1);
    expect(b[6][EventType.mood], 1);
  });

  test('summary', () {
    final s = LogSummary([
      ev(EventType.exercise, monday),
      ev(EventType.mood, monday, 'Happy'),
      ev(EventType.mood, monday, 'Happy'),
      ev(EventType.mood, monday, 'Calm'),
      ev(EventType.fall, monday),
    ]);
    expect(s.reps, 1);
    expect(s.falls, 1);
    expect(s.topMood, 'Happy');
  });

  test('event row round trip', () {
    final e = DetectionEvent(
      type: EventType.gesture,
      label: 'Both hands up: Stop',
      confidence: 0.8,
      source: EventSource.espCam,
      createdAt: DateTime(2026, 12, 1, 10),
      meta: const {'robotConnected': true},
    );
    final row = e.toRow('7')..['id'] = 1;
    final back = DetectionEvent.fromRow(row);
    expect(back.type, EventType.gesture);
    expect(back.source, EventSource.espCam);
    expect(back.meta['robotConnected'], true);
    expect(row['user_id'], 7);
  });
}
