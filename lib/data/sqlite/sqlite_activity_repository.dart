import '../db/app_database.dart';
import '../models/activity.dart';
import '../repositories/activity_repository.dart';

class SqliteActivityRepository implements ActivityRepository {
  SqliteActivityRepository(this._db);
  final AppDatabase _db;

  @override
  Future<void> add(String userId, ActivityRecord r) async {
    await _db.db.insert('activity_records', {
      'user_id': int.tryParse(userId) ?? userId,
      'kind': r.kind.name,
      'title': r.title,
      'source': r.source.name,
      'completed': r.completed ? 1 : 0,
      'score': r.score,
      'created_at': r.createdAt.millisecondsSinceEpoch,
    });
  }

  @override
  Future<List<ActivityRecord>> recent(String userId, {int limit = 30}) async {
    final rows = await _db.db.query(
      'activity_records',
      where: 'user_id = ?',
      whereArgs: [int.tryParse(userId) ?? userId],
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows
        .map((r) => ActivityRecord(
              id: r['id'] as int?,
              kind: ActivityKind.tryParse(r['kind'] as String?) ?? ActivityKind.question,
              title: r['title']! as String,
              source: r['source'] == 'ai' ? ActivitySource.ai : ActivitySource.offline,
              completed: r['completed'] == 1,
              score: r['score'] as int?,
              createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
            ))
        .toList();
  }
}
