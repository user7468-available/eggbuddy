import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Owns the single local SQLite database.
///
/// Only the `sqlite/` repository implementations talk to this class. The rest
/// of the app goes through the abstract repositories in `repositories/`, so
/// swapping to Firebase later means writing new repository classes and
/// changing the providers in `data/providers.dart` — nothing else.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const _name = 'egg_buddy.db';
  static const _version = 1;

  static Future<AppDatabase> open({String? path}) async {
    final dbPath = path ?? p.join(await getDatabasesPath(), _name);
    final db = await openDatabase(
      dbPath,
      version: _version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        final batch = db.batch();
        batch.execute('''
          CREATE TABLE users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT NOT NULL UNIQUE,
            display_name TEXT NOT NULL,
            password_hash TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
        batch.execute('''
          CREATE TABLE detection_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            type TEXT NOT NULL,
            label TEXT NOT NULL,
            confidence REAL NOT NULL,
            source TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            meta TEXT
          )
        ''');
        batch.execute(
            'CREATE INDEX idx_events_user_time ON detection_events(user_id, created_at)');
        batch.execute('''
          CREATE TABLE activity_records (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            kind TEXT NOT NULL,
            title TEXT NOT NULL,
            source TEXT NOT NULL,
            completed INTEGER NOT NULL,
            score INTEGER,
            created_at INTEGER NOT NULL
          )
        ''');
        batch.execute(
            'CREATE INDEX idx_activity_user_time ON activity_records(user_id, created_at)');
        await batch.commit(noResult: true);
      },
    );
    return AppDatabase._(db);
  }
}
