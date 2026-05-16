import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_theme.dart';
import '../core/authorization.dart';
import '../features/auth/auth_provider.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/user_management_screen.dart';
import '../features/credit/customer_detail_screen.dart';
import '../features/credit/ledger_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/sales/pos_screen.dart';
import '../features/stock/stock_screen.dart';
import '../features/sync/dead_letter_screen.dart';

class RouteNames {
  static const String home = '/';
  static const String login = '/login';
  static const String reports = '/reports';
  static const String pos = '/pos';
  static const String stock = '/stock';
  static const String credit = '/credit';
  static const String deadLetter = '/dead-letter';
  static const String customerDetail = '/credit/customer';
  static const String saleDetail = '/sales/detail';
  static const String stockItem = '/stock/item';
  static const String userManagement = '/users';
}

class ShellTabIndexController extends Notifier<int> {
  @override
  int build() => 0;

  void setIndex(int value) => state = value;
}

final shellTabIndexProvider =
    NotifierProvider<ShellTabIndexController, int>(ShellTabIndexController.new);

class AppRouter extends StatelessWidget {
  const AppRouter({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SSMCS',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      initialRoute: RouteNames.home,
      routes: <String, WidgetBuilder>{
        RouteNames.home: (_) => const AuthGate(),
        RouteNames.login: (_) => const LoginScreen(),
        RouteNames.reports: (_) => const ReportsScreen(),
        RouteNames.pos: (_) => const PosScreen(),
        RouteNames.stock: (_) => const StockScreen(),
        RouteNames.credit: (_) => const LedgerScreen(),
        RouteNames.deadLetter: (_) => const DeadLetterScreen(),
        RouteNames.userManagement: (_) => const UserManagementScreen(),
      },
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case RouteNames.customerDetail:
            final customerId = settings.arguments as String;
            return MaterialPageRoute(
              builder: (_) => CustomerDetailScreen(customerId: customerId),
              settings: settings,
            );
          case RouteNames.saleDetail:
            return MaterialPageRoute(
              builder: (_) => SaleDetailScreen(payload: settings.arguments),
              settings: settings,
            );
          case RouteNames.stockItem:
            return MaterialPageRoute(
              builder: (_) =>
                  StockScreen(initialFilter: settings.arguments as String?),
              settings: settings,
            );
          default:
            return null;
        }
      },
    );
  }
}

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isAuthenticated) {
      return const LoginScreen();
    }

    // Redirect logic: If owner and just signed up, you might want to force them to
    // a specific setup page. For now, we show the RoleShell which handles role-based tabs.
    return const RoleShell();
  }
}

class RoleShell extends ConsumerStatefulWidget {
  const RoleShell({super.key});

  @override
  ConsumerState<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends ConsumerState<RoleShell> {
  @override
  Widget build(BuildContext context) {
    final user =
        ref.watch(authControllerProvider.select((state) => state.user));
    if (user == null) {
      return const LoginScreen();
    }

    final index = ref.watch(shellTabIndexProvider);

    // Define all available screens
    final tabs = const <Widget>[
      DashboardScreen(),
      PosScreen(),
      StockScreen(),
      LedgerScreen(),
      ReportsScreen(),
      UserManagementScreen(), // Added to tabs
    ];

    // Define ALL possible destinations (will be filtered by role)
    final allDestinations = <NavigationDestination>[
      const NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Home'),
      const NavigationDestination(
          icon: Icon(Icons.shopping_cart_outlined),
          selectedIcon: Icon(Icons.shopping_cart),
          label: 'Sales'),
      const NavigationDestination(
          icon: Icon(Icons.inventory_2_outlined),
          selectedIcon: Icon(Icons.inventory_2),
          label: 'Stock'),
      const NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Credit'),
      const NavigationDestination(
          icon: Icon(Icons.bar_chart_outlined),
          selectedIcon: Icon(Icons.bar_chart),
          label: 'Reports'),
      if (user.role == AppRole.owner || user.role == AppRole.manager)
        const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Admin'),
    ];

    final allowedTabs = AuthorizationHelper.getAllowedTabs(user.role);
    
    // Filter destinations to only show authorized tabs
    final destinations = <NavigationDestination>[];
    for (int i = 0; i < allDestinations.length; i++) {
      if (allowedTabs.contains(i)) {
        destinations.add(allDestinations[i]);
      }
    }

    // If it's an owner's first time, we could potentially force safeIndex to the Admin tab (index 5)
    // but usually, letting them choose via the BottomNav is better.
    final safeIndex = allowedTabs.contains(index) ? index : allowedTabs.first;

    if (safeIndex != index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(shellTabIndexProvider.notifier).setIndex(safeIndex);
      });
    }

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: allowedTabs.indexOf(safeIndex),
        onDestinationSelected: (viewIndex) {
          final actualTabIndex = allowedTabs[viewIndex];
          ref.read(shellTabIndexProvider.notifier).setIndex(actualTabIndex);
        },
        indicatorColor: AppColors.shopGreen.withValues(alpha: 0.12),
        destinations: destinations,
      ),
    );
  }
}

class SaleDetailScreen extends StatelessWidget {
  const SaleDetailScreen({super.key, required this.payload});

  final Object? payload;

  @override
  Widget build(BuildContext context) {
    final message = payload?.toString() ?? 'Sale detail';
    return Scaffold(
      appBar: AppBar(title: const Text('Sale Detail')),
      body: Center(child: Text(message)),
    );
  }
}
