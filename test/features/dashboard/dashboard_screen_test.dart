import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssmcs_app/data/providers.dart';
import 'package:ssmcs_app/features/dashboard/dashboard_screen.dart';

import '../test_shop_repository.dart';

void main() {
  testWidgets('dashboard renders revenue card stats and sales list', (tester) async {
    final repo = FakeShopRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shopRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: const DashboardScreen(),
          onGenerateRoute: (settings) => MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('reports')),
            settings: settings,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Daily Revenue'), findsOneWidget);
    expect(find.text('Sales Today'), findsOneWidget);
    expect(find.text('Items Sold'), findsOneWidget);
    expect(find.text('Credit Outstanding'), findsOneWidget);
    expect(find.text('Stock items'), findsOneWidget);
    expect(find.text('Recent sales'), findsOneWidget);
    expect(find.text('Low stock'), findsOneWidget);
    expect(find.text('Sugar 1kg, Milk 500ml'), findsOneWidget);
    expect(find.text('Sugar 1kg'), findsWidgets);
  });
}
