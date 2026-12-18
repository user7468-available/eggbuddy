import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/activity.dart';
import '../models/app_user.dart';
import '../models/detection_event.dart';
import '../repositories/activity_repository.dart';
import '../repositories/auth_repository.dart';
import '../repositories/event_repository.dart';
import '../security/password_hasher.dart';
import '../../core/i18n.dart';

/// Repositories backed by SharedPreferences (= browser localStorage on the
/// web). Used for the web preview, where sqflite isn't available. Same
/// interfaces as the SQLite versions — this is the "swappable data layer".

const _usersKey = 'web_users';
const _sessionKey = 'session_user_id';
String _eventsKey(String uid) => 'web_events_$uid';
String _activitiesKey(String uid) => 'web_activities_$uid';

List<Map<String, Object?>> _readList(SharedPreferences p, String key) {
  final raw = p.getString(key);
  if (raw == null) return [];
  try {
    return (jsonDecode(raw) as List).cast<Map>().map((m) => m.cast<String, Object?>()).toList();
  } catch (_) {
    return [];
  }
}

Future<void> _writeList(SharedPreferences p, String key, List<Map<String, Object?>> v) =>
    p.setString(key, jsonEncode(v));

class PrefsAuthRepository implements AuthRepository {
  PrefsAuthRepository(this._p);
  final SharedPreferences _p;

  @override
  Future<AppUser> register({
    required String username,
    required String displayName,
    required String password,
  }) async {
    final name = username.trim().toLowerCase();
    final users = _readList(_p, _usersKey);
    if (users.any((u) => u['username'] == name)) {
      throw AuthException(tr('That username is already taken.'));
    }
    final id = users.isEmpty
        ? 1
        : users.map((u) => u['id']! as int).reduce((a, b) => a > b ? a : b) + 1;
    final now = DateTime.now();
    users.add({
      'id': id,
      'username': name,
      'display_name': displayName.trim(),
      'password_hash': await PasswordHasher.hash(password),
      'created_at': now.millisecondsSinceEpoch,
    });
    await _writeList(_p, _usersKey, users);
    await _p.setString(_sessionKey, '$id');
    return AppUser(id: '$id', username: name, displayName: displayName.trim(), createdAt: now);
  }

  @override
  Future<AppUser> signIn({required String username, required String password}) async {
    final fail = AuthException(tr('Wrong username or password.'));
    final name = username.trim().toLowerCase();
    final match = _readList(_p, _usersKey).where((u) => u['username'] == name).toList();
    if (match.isEmpty) {
      await PasswordHasher.hash(password);
      throw fail;
    }
    final u = match.first;
    if (!await PasswordHasher.verify(password, u['password_hash']! as String)) throw fail;
    await _p.setString(_sessionKey, '${u['id']}');
    return _user(u);
  }

  @override
  Future<void> signOut() => _p.remove(_sessionKey);

  @override
  Future<AppUser?> currentUser() async {
    final id = _p.getString(_sessionKey);
    if (id == null) return null;
    final match = _readList(_p, _usersKey).where((u) => '${u['id']}' == id).toList();
    if (match.isEmpty) {
      await _p.remove(_sessionKey);
      return null;
    }
    return _user(match.first);
  }

  AppUser _user(Map<String, Object?> u) => AppUser(
        id: '${u['id']}',
        username: u['username']! as String,
        displayName: u['display_name']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(u['created_at']! as int),
      );
}

class PrefsEventRepository implements EventRepository {
  PrefsEventRepository(this._p);
  final SharedPreferences _p;
  final _changes = StreamController<void>.broadcast();

  /// Keep localStorage small.
  static const _maxEvents = 2000;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> add(String userId, DetectionEvent event) async {
    final list = _readList(_p, _eventsKey(userId));
    final nextId = list.isEmpty ? 1 : (list.last['id']! as int) + 1;
    list.add({...event.toRow(userId), 'id': nextId});
    if (list.length > _maxEvents) list.removeRange(0, list.length - _maxEvents);
    await _writeList(_p, _eventsKey(userId), list);
    _changes.add(null);
  }

  @override
  Future<List<DetectionEvent>> between(String userId, DateTime start, DateTime end) async {
    final s = start.millisecondsSinceEpoch, e = end.millisecondsSinceEpoch;
    final out = _readList(_p, _eventsKey(userId))
        .where((r) {
          final t = r['created_at']! as int;
          return t >= s && t < e;
        })
        .map(DetectionEvent.fromRow)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  @override
  Future<void> clear(String userId) async {
    await _p.remove(_eventsKey(userId));
    _changes.add(null);
  }
}

class PrefsActivityRepository implements ActivityRepository {
  PrefsActivityRepository(this._p);
  final SharedPreferences _p;

  @override
  Future<void> add(String userId, ActivityRecord r) async {
    final list = _readList(_p, _activitiesKey(userId));
    list.add({
      'kind': r.kind.name,
      'title': r.title,
      'source': r.source.name,
      'completed': r.completed,
      'score': r.score,
      'created_at': r.createdAt.millisecondsSinceEpoch,
    });
    if (list.length > 200) list.removeRange(0, list.length - 200);
    await _writeList(_p, _activitiesKey(userId), list);
  }

  @override
  Future<List<ActivityRecord>> recent(String userId, {int limit = 30}) async {
    final list = _readList(_p, _activitiesKey(userId)).reversed.take(limit);
    return list
        .map((r) => ActivityRecord(
              kind: ActivityKind.tryParse(r['kind'] as String?) ?? ActivityKind.question,
              title: r['title']! as String,
              source: r['source'] == 'ai' ? ActivitySource.ai : ActivitySource.offline,
              completed: r['completed'] == true,
              score: r['score'] as int?,
              createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
            ))
        .toList();
  }
}
