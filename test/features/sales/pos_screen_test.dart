import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssmcs_app/data/providers.dart';
import 'package:ssmcs_app/features/sales/pos_screen.dart';

import '../test_shop_repository.dart';

void main() {
  testWidgets('tap item adds to cart and complete sale clears cart', (tester) async {
    final repo = FakeShopRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shopRepositoryProvider.overrideWithValue(repo),
          syncServiceProvider.overrideWithValue(noopSyncService),
        ],
        child: MaterialApp(
          home: const PosScreen(),
          onGenerateRoute: (settings) => MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('reports')),
            settings: settings,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Sugar 1kg').first);
    await tester.pumpAndSettle();
    expect(find.text('Cart is empty'), findsNothing);
    expect(find.text('Sugar 1kg'), findsWidgets);
    expect(find.text('Categories'), findsNothing);
    expect(find.text('All'), findsNothing);

    await tester.tap(find.byIcon(Icons.add).last);
    await tester.pumpAndSettle();
    expect(find.text('2'), findsWidgets);

    await tester.tap(find.text('CASH'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Complete Sale'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Complete Sale'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Cart is empty'), findsOneWidget);
  });
}
