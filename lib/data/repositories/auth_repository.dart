import '../models/app_user.dart';

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Storage-agnostic authentication contract.
abstract class AuthRepository {
  Future<AppUser> register({
    required String username,
    required String displayName,
    required String password,
  });

  Future<AppUser> signIn({required String username, required String password});

  Future<void> signOut();

  /// The signed-in user restored from the saved session, or null.
  Future<AppUser?> currentUser();
}
