import 'dart:convert';

/// Kinds of things the app records in the daily log.
enum EventType {
  fall('Fall alert'),
  exercise('Exercise'),
  mood('Mood'),
  gesture('Gesture'),
  touch('Robot touch'),
  activity('Activity');

  const EventType(this.label);
  final String label;

  static EventType fromName(String s) =>
      EventType.values.firstWhere((e) => e.name == s, orElse: () => EventType.activity);
}

/// Where a detection came from.
enum EventSource {
  phoneCamera,
  espCam,
  robot,
  app;

  static EventSource fromName(String s) =>
      EventSource.values.firstWhere((e) => e.name == s, orElse: () => EventSource.app);
}

class DetectionEvent {
  const DetectionEvent({
    this.id,
    required this.type,
    required this.label,
    required this.confidence,
    required this.source,
    required this.createdAt,
    this.meta = const {},
  });

  final int? id;
  final EventType type;

  /// Human readable detail, e.g. "Squat", "Happy", "Hand up: forward".
  final String label;

  /// 0..1
  final double confidence;
  final EventSource source;
  final DateTime createdAt;
  final Map<String, Object?> meta;

  Map<String, Object?> toRow(String userId) => {
        'user_id': int.tryParse(userId) ?? userId,
        'type': type.name,
        'label': label,
        'confidence': confidence,
        'source': source.name,
        'created_at': createdAt.millisecondsSinceEpoch,
        'meta': meta.isEmpty ? null : jsonEncode(meta),
      };

  static DetectionEvent fromRow(Map<String, Object?> r) => DetectionEvent(
        id: r['id'] as int?,
        type: EventType.fromName(r['type']! as String),
        label: r['label']! as String,
        confidence: (r['confidence']! as num).toDouble(),
        source: EventSource.fromName(r['source']! as String),
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
        meta: r['meta'] == null
            ? const {}
            : (jsonDecode(r['meta']! as String) as Map).cast<String, Object?>(),
      );
}
