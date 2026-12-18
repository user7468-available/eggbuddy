import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../data/models/app_user.dart';
import '../../data/providers.dart';
import '../../data/repositories/auth_repository.dart';

/// Holds the signed-in user (null = signed out).
class AuthController extends AsyncNotifier<AppUser?> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  Future<AppUser?> build() => ref.watch(authRepositoryProvider).currentUser();

  /// Returns an error message, or null on success.
  Future<String?> signIn(String username, String password) =>
      _run(() => _repo.signIn(username: username, password: password));

  Future<String?> register(
          String username, String displayName, String password) =>
      _run(() => _repo.register(
            username: username,
            displayName: displayName,
            password: password,
          ));

  Future<void> signOut() async {
    await _repo.signOut();
    state = const AsyncData(null);
  }

  Future<String?> _run(Future<AppUser> Function() action) async {
    try {
      final user = await action();
      state = AsyncData(user);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return tr('Something went wrong. Try again.');
    }
  }
}

final authControllerProvider =
    AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);

/// Convenience: the current user (throws if called while signed out).
final currentUserProvider = Provider<AppUser>((ref) {
  final user = ref.watch(authControllerProvider).value;
  if (user == null) throw StateError('No signed-in user');
  return user;
});

class AuthValidators {
  static final _username = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

  static String? username(String? v) {
    if (v == null || v.trim().isEmpty) return tr('Enter a username');
    if (!_username.hasMatch(v.trim())) {
      return tr('3–20 letters, numbers or _');
    }
    return null;
  }

  static String? displayName(String? v) {
    if (v == null || v.trim().isEmpty) return tr('Enter your name');
    if (v.trim().length > 40) return tr('Keep it under 40 letters');
    return null;
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return tr('Enter a password');
    if (v.length < 6) return tr('At least 6 characters');
    return null;
  }
}
