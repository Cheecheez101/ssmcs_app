import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ssmcs_app/main.dart';
import 'package:ssmcs_app/data/auth_session_store.dart';
import 'package:ssmcs_app/features/auth/auth_provider.dart';
import 'features/test_shop_repository.dart';
import 'package:ssmcs_app/data/providers.dart';

void main() {
  testWidgets('Dashboard smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shopRepositoryProvider.overrideWithValue(FakeShopRepository()),
          authBootstrapProvider.overrideWithValue(
            authStateFromCache(
              const CachedAuthSession(
                accessToken: 'token-1',
                subject: 'sub-1',
                shopId: 'shop-1',
                role: 'owner',
                identifier: 'owner@example.com',
                name: 'owner',
                userId: 'user-1',
                isShopAdmin: true,
              ),
            ),
          ),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pump();

    expect(find.text('Daily Revenue'), findsOneWidget);
    expect(find.text('Sales Today'), findsOneWidget);
    expect(find.text('Recent sales'), findsOneWidget);
  });
}
