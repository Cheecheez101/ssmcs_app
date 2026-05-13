import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssmcs_app/data/providers.dart';
import 'package:ssmcs_app/features/stock/stock_screen.dart';

import '../test_shop_repository.dart';

void main() {
  testWidgets('low stock items are shown and restock sheet opens on swipe', (tester) async {
    final repo = FakeShopRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shopRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: StockScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Categories'), findsWidgets);
    expect(find.text('Items'), findsWidgets);
    expect(find.text('Sugar (1)'), findsOneWidget);
    expect(find.text('Maize Flour (1)'), findsOneWidget);

    final lowStockQuantity = tester.widget<Text>(find.text('3').first);
    expect(lowStockQuantity.style?.color, equals(const Color(0xFFB71C1C)));

    await tester.fling(find.text('Sugar 1kg').first, const Offset(400, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('Confirm Restock'), findsOneWidget);
  });
}
