import 'package:flutter_test/flutter_test.dart';
import 'package:ssmcs_app/data/auth_session_store.dart';
import 'package:ssmcs_app/features/auth/auth_provider.dart';

void main() {
  test('auth state can be restored from cached session', () {
    final cached = CachedAuthSession(
      accessToken: 'token-1',
      subject: 'sub-1',
      shopId: 'shop-1',
      role: 'owner',
      identifier: 'owner@example.com',
      name: 'owner',
      userId: 'user-1',
      isShopAdmin: true,
    );

    final state = authStateFromCache(cached);

    expect(state.isAuthenticated, isTrue);
    expect(state.user?.shopId, 'shop-1');
    expect(state.session?.accessToken, 'token-1');
    expect(state.user?.isShopAdmin, isTrue);
  });
}
