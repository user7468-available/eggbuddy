import '../models/activity.dart';

/// Storage-agnostic history of played activities.
abstract class ActivityRepository {
  Future<void> add(String userId, ActivityRecord record);
  Future<List<ActivityRecord>> recent(String userId, {int limit = 30});
}
