class CachedAuthSession {
  const CachedAuthSession({
    required this.accessToken,
    required this.subject,
    required this.shopId,
    required this.role,
    required this.identifier,
    required this.name,
    required this.userId,
    required this.isShopAdmin,
  });

  final String accessToken;
  final String subject;
  final String shopId;
  final String role;
  final String identifier;
  final String name;
  final String? userId;
  final bool isShopAdmin;
}

class AuthSessionStore {
  static CachedAuthSession? _cached;

  Future<void> save(CachedAuthSession session) async {
    _cached = session;
  }

  Future<CachedAuthSession?> read() async {
    return _cached;
  }

  Future<void> clear() async {
    _cached = null;
  }
}
