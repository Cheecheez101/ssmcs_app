import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth_session_store.dart';
import '../../data/backend_api_client.dart';

enum AppRole {
  owner,
  manager,
  cashier,
  auditor;

  static AppRole fromString(String value) {
    return switch (value.toLowerCase()) {
      'owner' => AppRole.owner,
      'manager' => AppRole.manager,
      'auditor' => AppRole.auditor,
      _ => AppRole.cashier,
    };
  }

  String toJson() => name.toLowerCase();
}

class AuthUser {
  const AuthUser({
    required this.identifier,
    required this.name,
    required this.role,
    required this.shopId,
    this.userId,
    this.isShopAdmin = false,
  });

  final String identifier;
  final String name;
  final AppRole role;
  final String shopId;
  final String? userId;
  final bool isShopAdmin;
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.subject,
    required this.shopId,
    required this.role,
  });

  final String accessToken;
  final String subject;
  final String shopId;
  final AppRole role;
}

class AuthState {
  const AuthState({
    this.user,
    this.session,
    this.isLoading = false,
    this.error,
  });

  final AuthUser? user;
  final AuthSession? session;
  final bool isLoading;
  final String? error;

  bool get isAuthenticated => user != null && session != null;

  AuthState copyWith({
    AuthUser? user,
    AuthSession? session,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      user: user ?? this.user,
      session: session ?? this.session,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : error ?? this.error,
    );
  }
}

class AuthController extends Notifier<AuthState> {
  final AuthSessionStore _cache = AuthSessionStore();

  @override
  AuthState build() => ref.watch(authBootstrapProvider);

  bool get canUseBiometric => false;

  Future<void> signIn({
    required String phone,
    required String? shopId,
    required String password,
    String loginType = 'user',
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final response = await BackendApiClient().login(
        phone: phone,
        shopId: shopId,
        password: password,
        loginType: loginType,
      );
      state = _authedState(
        identifier: phone,
        token: response['access_token'] as String,
        userId: response['user_id'] as String?,
        name: response['name'] as String?,
      );
      await _cache.save(_cachedFromState(state));
    } on DioException catch (error) {
      state = state.copyWith(isLoading: false, error: _messageFromDio(error));
    }
  }

  Future<void> signUp({
    required String identifier,
    required String password,
    required String shopId,
    AppRole role = AppRole.cashier,
    bool isShopAdmin = false,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final response = await BackendApiClient().signup(
        identifier: identifier,
        password: password,
        shopId: shopId,
        role: role.toJson(),
        isShopAdmin: isShopAdmin,
      );
      state = _authedState(
        identifier: identifier,
        token: response['access_token'] as String,
      );
      await _cache.save(_cachedFromState(state));
    } on DioException catch (error) {
      state = state.copyWith(isLoading: false, error: _messageFromDio(error));
    }
  }

  void signOut() {
    unawaited(_cache.clear());
    state = const AuthState();
  }

  AuthState _authedState({
    required String identifier,
    required String token,
    String? userId,
    String? name,
  }) {
    final session = _sessionFromToken(token);
    final isShopAdmin = _isShopAdminFromToken(token) ??
        session.role == AppRole.owner || session.role == AppRole.manager;
    return AuthState(
      user: AuthUser(
        identifier: identifier.trim(),
        name: name ?? _displayNameFor(identifier),
        role: session.role,
        shopId: session.shopId,
        userId: userId ?? session.subject,
        isShopAdmin: isShopAdmin,
      ),
      session: session,
      isLoading: false,
    );
  }

  CachedAuthSession _cachedFromState(AuthState state) {
    final session = state.session!;
    final user = state.user!;
    return CachedAuthSession(
      accessToken: session.accessToken,
      subject: session.subject,
      shopId: session.shopId,
      role: session.role.toJson(),
      identifier: user.identifier,
      name: user.name,
      userId: user.userId,
      isShopAdmin: user.isShopAdmin,
    );
  }

  AuthSession _sessionFromToken(String token) {
    final role =
        AppRole.fromString(BackendApiClient.decodeJwtClaim(token, 'role'));
    return AuthSession(
      accessToken: token,
      subject: BackendApiClient.decodeJwtClaim(token, 'sub'),
      shopId: BackendApiClient.decodeJwtClaim(token, 'shop_id'),
      role: role,
    );
  }

  String _displayNameFor(String identifier) {
    return identifier.split('@').first;
  }

  bool? _isShopAdminFromToken(String token) {
    try {
      final claim = BackendApiClient.decodeJwtClaim(token, 'is_shop_admin');
      return claim.toLowerCase() == 'true' || claim == '1';
    } on FormatException {
      return null;
    }
  }

  String _messageFromDio(DioException error) {
    final data = error.response?.data;
    if (data is Map<String, dynamic> && data['detail'] is String) {
      return data['detail'] as String;
    }
    if (data is String && data.trim().isNotEmpty) {
      return data;
    }
    final statusCode = error.response?.statusCode;
    if (statusCode != null) {
      return 'Request failed ($statusCode)';
    }
    if (error.message != null && error.message!.trim().isNotEmpty) {
      return error.message!;
    }
    return 'Unable to sign in';
  }
}

AuthState authStateFromCache(CachedAuthSession? cached) {
  if (cached == null) {
    return const AuthState();
  }
  final role = AppRole.fromString(cached.role);
  return AuthState(
    user: AuthUser(
      identifier: cached.identifier,
      name: cached.name,
      role: role,
      shopId: cached.shopId,
      userId: cached.userId,
      isShopAdmin: cached.isShopAdmin,
    ),
    session: AuthSession(
      accessToken: cached.accessToken,
      subject: cached.subject,
      shopId: cached.shopId,
      role: role,
    ),
  );
}

final authBootstrapProvider = Provider<AuthState>((ref) => const AuthState());

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
