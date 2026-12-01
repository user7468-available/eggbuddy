import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db/app_database.dart';
import 'prefs/prefs_repositories.dart';
import 'repositories/activity_repository.dart';
import 'repositories/auth_repository.dart';
import 'repositories/event_repository.dart';
import 'sqlite/sqlite_activity_repository.dart';
import 'sqlite/sqlite_auth_repository.dart';
import 'sqlite/sqlite_event_repository.dart';

/// ---------------------------------------------------------------------------
/// Data layer wiring. To move to Firebase later, implement the abstract
/// repositories (e.g. `FirebaseAuthRepository implements AuthRepository`)
/// and return them from these providers. UI code only sees the interfaces.
///
/// Android uses SQLite; the web preview uses browser storage (no sqflite).
/// ---------------------------------------------------------------------------

/// Overridden in `main()` after SharedPreferences is loaded.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

/// Overridden in `main()` after the database is opened (Android only).
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('appDatabaseProvider not overridden'),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => kIsWeb
      ? PrefsAuthRepository(ref.watch(sharedPreferencesProvider))
      : SqliteAuthRepository(
          ref.watch(appDatabaseProvider),
          ref.watch(sharedPreferencesProvider),
        ),
);

final eventRepositoryProvider = Provider<EventRepository>(
  (ref) => kIsWeb
      ? PrefsEventRepository(ref.watch(sharedPreferencesProvider))
      : SqliteEventRepository(ref.watch(appDatabaseProvider)),
);

final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => kIsWeb
      ? PrefsActivityRepository(ref.watch(sharedPreferencesProvider))
      : SqliteActivityRepository(ref.watch(appDatabaseProvider)),
);
