import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/auth_controller.dart';
import 'models/detection_event.dart';
import 'providers.dart';

/// Small helper every feature uses to write to the daily log for the
/// signed-in user. Silently does nothing when nobody is signed in.
class EventLogger {
  EventLogger(this._ref);
  final Ref _ref;

  Future<void> log(
    EventType type,
    String label, {
    double confidence = 1.0,
    EventSource source = EventSource.app,
    Map<String, Object?> meta = const {},
  }) async {
    final user = _ref.read(authControllerProvider).value;
    if (user == null) return;
    try {
      await _ref.read(eventRepositoryProvider).add(
            user.id,
            DetectionEvent(
              type: type,
              label: label,
              confidence: confidence.clamp(0.0, 1.0),
              source: source,
              createdAt: DateTime.now(),
              meta: meta,
            ),
          );
    } catch (e) {
      debugPrint('EventLogger failed: $e');
    }
  }
}

final eventLoggerProvider = Provider<EventLogger>(EventLogger.new);
