import '../models/detection_event.dart';

/// Storage-agnostic log of detection events.
abstract class EventRepository {
  Future<void> add(String userId, DetectionEvent event);

  /// Events with `start <= createdAt < end`, newest first.
  Future<List<DetectionEvent>> between(
      String userId, DateTime start, DateTime end);

  /// Emits whenever events change (used to refresh the log screens).
  Stream<void> get changes;

  Future<void> clear(String userId);
}
