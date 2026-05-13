import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssmcs_app/core/router.dart';
import 'package:ssmcs_app/data/providers.dart';
import 'package:ssmcs_app/features/credit/customer_detail_screen.dart';
import 'package:ssmcs_app/features/credit/ledger_screen.dart';

import '../test_shop_repository.dart';

void main() {
  testWidgets('customer list renders overdue customer and payment sheet opens', (tester) async {
    final repo = FakeShopRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shopRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: const LedgerScreen(),
          onGenerateRoute: (settings) {
            if (settings.name == RouteNames.customerDetail) {
              return MaterialPageRoute(
                builder: (_) => CustomerDetailScreen(customerId: settings.arguments! as String),
                settings: settings,
              );
            }
            return null;
          },
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('John Kariuki'), findsOneWidget);
    expect(find.text('OVERDUE'), findsWidgets);

    await tester.tap(find.text('John Kariuki'));
    await tester.pumpAndSettle();
    expect(find.text('Record Payment'), findsOneWidget);

    await tester.tap(find.text('Record Payment'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm'), findsOneWidget);
  });
}
