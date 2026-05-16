import 'package:ssmcs_app/features/auth/auth_provider.dart';

/// Role-based authorization helper
/// Provides methods to check user permissions for various actions
class AuthorizationHelper {
  /// Check if user role is authorized to perform an action
  static bool canPerformAction(AppRole role, String action) {
    return switch ((role, action)) {
      // Dashboard access
      (_, 'view_dashboard') => true,
      
      // Sales (POS) - Owner, Manager, Cashier can access
      (AppRole.owner, 'create_sale') => true,
      (AppRole.manager, 'create_sale') => true,
      (AppRole.cashier, 'create_sale') => true,
      (AppRole.auditor, 'create_sale') => false,
      
      // Inventory/Stock management - Owner, Manager can manage
      (AppRole.owner, 'manage_inventory') => true,
      (AppRole.manager, 'manage_inventory') => true,
      (AppRole.cashier, 'manage_inventory') => false,
      (AppRole.auditor, 'manage_inventory') => false,
      
      // Add item - Owner, Manager only
      (AppRole.owner, 'add_item') => true,
      (AppRole.manager, 'add_item') => true,
      (AppRole.cashier, 'add_item') => false,
      (AppRole.auditor, 'add_item') => false,
      
      // Delete item - Owner only
      (AppRole.owner, 'delete_item') => true,
      (AppRole.manager, 'delete_item') => false,
      (AppRole.cashier, 'delete_item') => false,
      (AppRole.auditor, 'delete_item') => false,
      
      // Credit/Ledger - Owner, Manager, Auditor
      (AppRole.owner, 'view_credit') => true,
      (AppRole.manager, 'view_credit') => true,
      (AppRole.cashier, 'view_credit') => false,
      (AppRole.auditor, 'view_credit') => true,
      
      // Credit payments - Owner, Manager only
      (AppRole.owner, 'record_payment') => true,
      (AppRole.manager, 'record_payment') => true,
      (AppRole.cashier, 'record_payment') => false,
      (AppRole.auditor, 'record_payment') => false,
      
      // Reports - Owner, Manager, Auditor
      (AppRole.owner, 'view_reports') => true,
      (AppRole.manager, 'view_reports') => true,
      (AppRole.cashier, 'view_reports') => false,
      (AppRole.auditor, 'view_reports') => true,
      
      // User management - Owner only
      (AppRole.owner, 'manage_users') => true,
      (AppRole.manager, 'manage_users') => false,
      (AppRole.cashier, 'manage_users') => false,
      (AppRole.auditor, 'manage_users') => false,
      
      // Dead letter/conflict queue - Owner, Manager
      (AppRole.owner, 'view_dead_letter') => true,
      (AppRole.manager, 'view_dead_letter') => true,
      (AppRole.cashier, 'view_dead_letter') => false,
      (AppRole.auditor, 'view_dead_letter') => false,
      
      _ => false,
    };
  }

  /// Get allowed tabs for a role (returns tab indices)
  static List<int> getAllowedTabs(AppRole role) {
    return switch (role) {
      AppRole.owner => <int>[0, 1, 2, 3, 4, 5], // All tabs
      AppRole.manager => <int>[0, 1, 2, 3, 4, 5], // All tabs
      AppRole.cashier => <int>[0, 1, 2], // Home, Sales, Stock
      AppRole.auditor => <int>[0, 4], // Home, Reports
    };
  }

  /// Get screen titles visible for each role
  static List<String> getVisibleScreens(AppRole role) {
    return switch (role) {
      AppRole.owner => ['Home', 'Sales', 'Stock', 'Credit', 'Reports', 'Admin'],
      AppRole.manager => ['Home', 'Sales', 'Stock', 'Credit', 'Reports', 'Admin'],
      AppRole.cashier => ['Home', 'Sales', 'Stock'],
      AppRole.auditor => ['Home', 'Reports'],
    };
  }
}
