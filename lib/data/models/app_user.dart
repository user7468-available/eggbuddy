class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.createdAt,
  });

  /// String id so a Firebase uid can be used later without changing callers.
  final String id;
  final String username;
  final String displayName;
  final DateTime createdAt;
}
