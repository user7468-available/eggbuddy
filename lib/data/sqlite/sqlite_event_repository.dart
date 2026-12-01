import 'dart:async';

import '../db/app_database.dart';
import '../models/detection_event.dart';
import '../repositories/event_repository.dart';

class SqliteEventRepository implements EventRepository {
  SqliteEventRepository(this._db);

  final AppDatabase _db;
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> add(String userId, DetectionEvent event) async {
    await _db.db.insert('detection_events', event.toRow(userId));
    _changes.add(null);
  }

  @override
  Future<List<DetectionEvent>> between(
      String userId, DateTime start, DateTime end) async {
    final rows = await _db.db.query(
      'detection_events',
      where: 'user_id = ? AND created_at >= ? AND created_at < ?',
      whereArgs: [
        int.tryParse(userId) ?? userId,
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
      ],
      orderBy: 'created_at DESC',
    );
    return rows.map(DetectionEvent.fromRow).toList();
  }

  @override
  Future<void> clear(String userId) async {
    await _db.db.delete('detection_events',
        where: 'user_id = ?', whereArgs: [int.tryParse(userId) ?? userId]);
    _changes.add(null);
  }
}
