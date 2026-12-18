import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/app_user.dart';
import '../repositories/auth_repository.dart';
import '../security/password_hasher.dart';
import '../../core/i18n.dart';

class SqliteAuthRepository implements AuthRepository {
  SqliteAuthRepository(this._db, this._prefs);

  final AppDatabase _db;
  final SharedPreferences _prefs;

  static const _sessionKey = 'session_user_id';

  @override
  Future<AppUser> register({
    required String username,
    required String displayName,
    required String password,
  }) async {
    final name = username.trim().toLowerCase();
    final existing = await _db.db
        .query('users', where: 'username = ?', whereArgs: [name], limit: 1);
    if (existing.isNotEmpty) {
      throw AuthException(tr('That username is already taken.'));
    }
    final hash = await PasswordHasher.hash(password);
    final now = DateTime.now();
    try {
      final id = await _db.db.insert('users', {
        'username': name,
        'display_name': displayName.trim(),
        'password_hash': hash,
        'created_at': now.millisecondsSinceEpoch,
      });
      await _prefs.setString(_sessionKey, '$id');
      return AppUser(
        id: '$id',
        username: name,
        displayName: displayName.trim(),
        createdAt: now,
      );
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw AuthException(tr('That username is already taken.'));
      }
      rethrow;
    }
  }

  @override
  Future<AppUser> signIn({
    required String username,
    required String password,
  }) async {
    final rows = await _db.db.query('users',
        where: 'username = ?',
        whereArgs: [username.trim().toLowerCase()],
        limit: 1);
    // Same message for unknown user and wrong password.
    final fail = AuthException(tr('Wrong username or password.'));
    if (rows.isEmpty) {
      // Burn similar time to avoid revealing which usernames exist.
      await PasswordHasher.hash(password);
      throw fail;
    }
    final row = rows.first;
    final ok =
        await PasswordHasher.verify(password, row['password_hash']! as String);
    if (!ok) throw fail;
    await _prefs.setString(_sessionKey, '${row['id']}');
    return _fromRow(row);
  }

  @override
  Future<void> signOut() => _prefs.remove(_sessionKey);

  @override
  Future<AppUser?> currentUser() async {
    final id = _prefs.getString(_sessionKey);
    if (id == null) return null;
    final rows = await _db.db.query('users',
        where: 'id = ?', whereArgs: [int.tryParse(id) ?? -1], limit: 1);
    if (rows.isEmpty) {
      await _prefs.remove(_sessionKey);
      return null;
    }
    return _fromRow(rows.first);
  }

  AppUser _fromRow(Map<String, Object?> r) => AppUser(
        id: '${r['id']}',
        username: r['username']! as String,
        displayName: r['display_name']! as String,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
      );
}
