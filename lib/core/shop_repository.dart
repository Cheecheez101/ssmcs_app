import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../data/sync_queue_store.dart';
import 'app_theme.dart';

enum ReportRange { today, week, month }

@immutable
class ShopItem {
  const ShopItem({
    required this.id,
    required this.category,
    required this.name,
    required this.unit,
    required this.price,
    required this.quantity,
    required this.isFavorite,
    required this.vatRate,
    this.barcode,
  });

  final String id;
  final String category;
  final String name;
  final String unit;
  final double price;
  final int quantity;
  final bool isFavorite;
  final double vatRate;
  final String? barcode;

  factory ShopItem.fromMap(Map<String, Object?> row) {
    return ShopItem(
      id: row['id']! as String,
      category: (row['category'] as String?) ?? '',
      name: row['name']! as String,
      unit: row['unit']! as String,
      price: (row['price'] as num).toDouble(),
      quantity: (row['quantity'] as num).toInt(),
      isFavorite: (row['is_favorite'] as num?)?.toInt() == 1 || row['is_favorite'] == true,
      vatRate: (row['vat_rate'] as num?)?.toDouble() ?? 16,
      barcode: row['barcode'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'category': category,
      'name': name,
      'unit': unit,
      'price': price,
      'quantity': quantity,
      'is_favorite': isFavorite ? 1 : 0,
      'vat_rate': vatRate,
      'barcode': barcode,
    };
  }
}

@immutable
class CartLine {
  const CartLine({
    required this.item,
    required this.quantity,
  });

  final ShopItem item;
  final int quantity;

  double get lineTotal => item.price * quantity;

  Map<String, Object?> toMap(String saleId) {
    return <String, Object?>{
      'sale_id': saleId,
      'item_id': item.id,
      'item_name': item.name,
      'quantity': quantity,
      'unit_price': item.price,
    };
  }
}

@immutable
class LowStockItem {
  const LowStockItem({
    required this.name,
    required this.quantity,
  });

  final String name;
  final int quantity;
}

@immutable
class SaleSummary {
  const SaleSummary({
    required this.id,
    required this.itemNames,
    required this.amount,
    required this.paymentMethod,
    required this.createdAt,
  });

  final String id;
  final String itemNames;
  final double amount;
  final String paymentMethod;
  final DateTime createdAt;
}

@immutable
class ActivityEntry {
  const ActivityEntry({
    required this.title,
    required this.subtitle,
    required this.kind,
    required this.createdAt,
  });

  final String title;
  final String subtitle;
  final String kind;
  final DateTime createdAt;
}

@immutable
class DashboardSnapshot {
  const DashboardSnapshot({
    required this.shopName,
    required this.today,
    required this.revenueToday,
    required this.revenueYesterday,
    required this.salesToday,
    required this.itemsSoldToday,
    required this.creditOutstanding,
    required this.lowStockItems,
    required this.recentSales,
    required this.recentActivity,
  });

  final String shopName;
  final DateTime today;
  final double revenueToday;
  final double revenueYesterday;
  final int salesToday;
  final int itemsSoldToday;
  final double creditOutstanding;
  final List<LowStockItem> lowStockItems;
  final List<SaleSummary> recentSales;
  final List<ActivityEntry> recentActivity;

  double get deltaPercent {
    if (revenueYesterday == 0) return revenueToday == 0 ? 0 : 100;
    return ((revenueToday - revenueYesterday) / revenueYesterday) * 100;
  }
}

@immutable
class CreditCustomerSummary {
  const CreditCustomerSummary({
    required this.id,
    required this.name,
    required this.phone,
    required this.outstanding,
    required this.limit,
    required this.overdue,
  });

  final String id;
  final String name;
  final String phone;
  final double outstanding;
  final double limit;
  final bool overdue;
}

@immutable
class CreditTransaction {
  const CreditTransaction({
    required this.date,
    required this.amount,
    required this.kind,
  });

  final DateTime date;
  final double amount;
  final String kind;
}

@immutable
class CreditCustomerDetail {
  const CreditCustomerDetail({
    required this.id,
    required this.name,
    required this.phone,
    required this.outstanding,
    required this.limit,
    required this.overdue,
    required this.transactions,
  });

  final String id;
  final String name;
  final String phone;
  final double outstanding;
  final double limit;
  final bool overdue;
  final List<CreditTransaction> transactions;

  double get used => outstanding;
  double get remaining => (limit - outstanding).clamp(0.0, limit).toDouble();
  double get progress => limit <= 0 ? 0 : (used / limit).clamp(0.0, 1.0).toDouble();
}

@immutable
class ReportPoint {
  const ReportPoint({
    required this.label,
    required this.value,
  });

  final String label;
  final double value;
}

@immutable
class ReportTopItem {
  const ReportTopItem({
    required this.name,
    required this.units,
  });

  final String name;
  final int units;
}

@immutable
class ReportSnapshot {
  const ReportSnapshot({
    required this.totalRevenue,
    required this.totalTaxCollected,
    required this.totalSalesCount,
    required this.averageSaleValue,
    required this.points,
    required this.topSellingItems,
    this.categoryTotals = const <ReportPoint>[],
    this.brandTotals = const <ReportPoint>[],
  });

  final double totalRevenue;
  final double totalTaxCollected;
  final int totalSalesCount;
  final double averageSaleValue;
  final List<ReportPoint> points;
  final List<ReportTopItem> topSellingItems;
  final List<ReportPoint> categoryTotals;
  final List<ReportPoint> brandTotals;
}

abstract class ShopRepository {
  Future<void> ensureSeedData();
  Future<String> loadShopName();
  Future<void> updateShopName(String name);
  Future<List<String>> loadCategories();
  Future<List<ShopItem>> loadItems();
  Future<ShopItem?> findItemByBarcode(String barcode);
  Future<DashboardSnapshot> loadDashboard();
  Future<List<SaleSummary>> loadRecentSales({int limit = 5});
  Future<List<ActivityEntry>> loadRecentActivity({int limit = 5});
  Future<List<CreditCustomerSummary>> loadCustomers();
  Future<CreditCustomerDetail> loadCustomerDetail(String customerId);
  Future<ReportSnapshot> loadReports(ReportRange range);
  Future<void> completeSale({
    required List<CartLine> items,
    required String paymentMethod,
    String? customerId,
  });
  Future<void> restockItem(String itemId, int quantityToAdd);
  Future<void> addItem({
    required String category,
    required String name,
    required String unit,
    required double price,
    required double vatRate,
    required int openingStock,
    String? barcode,
  });
  Future<void> updateItem({
    required String itemId,
    required String category,
    required String name,
    required String unit,
    required double price,
    required double vatRate,
    String? barcode,
  });
  Future<void> deleteItem(String itemId);
  Future<void> toggleFavorite(String itemId);
  Future<void> recordCreditPayment({
    required String customerId,
    required double amount,
    required DateTime date,
  });
  Future<void> addCustomer({
    required String name,
    required String phone,
    required double creditLimit,
  });
}

class SqfliteShopRepository implements ShopRepository {
  SqfliteShopRepository(
    this._db, {
    required this.shopId,
    this.syncQueueStore,
    this.onMutated,
  });

  final Database _db;
  final String shopId;
  final SyncQueueStore? syncQueueStore;
  final Future<void> Function()? onMutated;
  bool _seeded = false;

  static const String itemsTable = 'shop_items';
  static const String salesTable = 'shop_sales';
  static const String saleLinesTable = 'shop_sale_lines';
  static const String customersTable = 'shop_customers';
  static const String creditTransactionsTable = 'shop_credit_transactions';
  static const String activitiesTable = 'shop_activities';
  static const String metaTable = 'shop_meta';
  static const String pendingSalesTable = 'pending_sales';

  @override
  Future<void> ensureSeedData() async {
    if (_seeded) return;
    await _createTables();
    _seeded = true;
  }

  Future<void> _createTables() async {
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS $itemsTable (
        id TEXT PRIMARY KEY,
        category TEXT NOT NULL DEFAULT '',
        name TEXT NOT NULL,
        unit TEXT NOT NULL,
        price REAL NOT NULL,
        quantity INTEGER NOT NULL,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        vat_rate REAL NOT NULL DEFAULT 16,
        barcode TEXT
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS $salesTable (
        id TEXT PRIMARY KEY,
        item_names TEXT NOT NULL,
        amount REAL NOT NULL,
        payment_method TEXT NOT NULL,
        customer_id TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS $saleLinesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        item_name TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        unit_price REAL NOT NULL
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS $customersTable (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        credit_limit REAL NOT NULL,
        credit_used REAL NOT NULL,
        overdue INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS $creditTransactionsTable (
        id TEXT PRIMARY KEY,
        customer_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        amount REAL NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS $activitiesTable (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        subtitle TEXT NOT NULL,
        kind TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS $metaTable (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS $pendingSalesTable (
        client_record_id TEXT PRIMARY KEY,
        idempotency_key TEXT NOT NULL,
        shop_id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT
      )
    ''');
  }

  @override
  Future<String> loadShopName() async {
    await ensureSeedData();
    final rows = await _db.query(metaTable, columns: ['value'], where: 'key = ?', whereArgs: ['shop_name'], limit: 1);
    return rows.isEmpty ? 'My Shop' : rows.first['value']! as String;
  }

  @override
  Future<void> updateShopName(String name) async {
    await ensureSeedData();
    await _db.insert(metaTable, {'key': 'shop_name', 'value': name}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<String>> loadCategories() async {
    await ensureSeedData();
    final rows = await _db.rawQuery('SELECT DISTINCT category FROM $itemsTable WHERE category IS NOT NULL AND category != "" ORDER BY category ASC');
    return rows.map((row) => row['category'] as String).where((v) => v.trim().isNotEmpty).toList();
  }

  @override
  Future<List<ShopItem>> loadItems() async {
    await ensureSeedData();
    final rows = await _db.query(itemsTable, orderBy: 'is_favorite DESC, name ASC');
    return rows.map((row) => ShopItem.fromMap(row)).toList();
  }

  @override
  Future<ShopItem?> findItemByBarcode(String barcode) async {
    await ensureSeedData();
    final rows = await _db.query(itemsTable, where: 'barcode = ?', whereArgs: [barcode], limit: 1);
    if (rows.isEmpty) return null;
    return ShopItem.fromMap(rows.first);
  }

  @override
  Future<DashboardSnapshot> loadDashboard() async {
    await ensureSeedData();
    final items = await loadItems();
    final sales = await loadRecentSales(limit: 50);
    final activity = await loadRecentActivity(limit: 5);
    final today = DateTime.now();
    final todaySales = sales.where((s) => _isSameDay(s.createdAt, today)).toList();
    final yesterdaySales = sales.where((s) => _isSameDay(s.createdAt, today.subtract(const Duration(days: 1)))).toList();
    final lowStock = items.where((i) => i.quantity < 5).map((i) => LowStockItem(name: i.name, quantity: i.quantity)).toList();
    
    return DashboardSnapshot(
      shopName: await loadShopName(),
      today: today,
      revenueToday: todaySales.fold(0, (sum, s) => sum + s.amount),
      revenueYesterday: yesterdaySales.fold(0, (sum, s) => sum + s.amount),
      salesToday: todaySales.length,
      itemsSoldToday: await _itemsSoldOnDay(today),
      creditOutstanding: await _creditOutstanding(),
      lowStockItems: lowStock,
      recentSales: sales.take(5).toList(),
      recentActivity: activity,
    );
  }

  @override
  Future<List<SaleSummary>> loadRecentSales({int limit = 5}) async {
    await ensureSeedData();
    final rows = await _db.query(salesTable, orderBy: 'created_at DESC', limit: limit);
    return rows.map((r) => SaleSummary(
      id: r['id'] as String,
      itemNames: r['item_names'] as String,
      amount: (r['amount'] as num).toDouble(),
      paymentMethod: r['payment_method'] as String,
      createdAt: DateTime.parse(r['created_at'] as String),
    )).toList();
  }

  @override
  Future<List<ActivityEntry>> loadRecentActivity({int limit = 5}) async {
    await ensureSeedData();
    final rows = await _db.query(activitiesTable, orderBy: 'created_at DESC', limit: limit);
    return rows.map((r) => ActivityEntry(
      title: r['title'] as String,
      subtitle: r['subtitle'] as String,
      kind: r['kind'] as String,
      createdAt: DateTime.parse(r['created_at'] as String),
    )).toList();
  }

  @override
  Future<List<CreditCustomerSummary>> loadCustomers() async {
    await ensureSeedData();
    final rows = await _db.query(customersTable, orderBy: 'overdue DESC, name ASC');
    return rows.map((r) => CreditCustomerSummary(
      id: r['id'] as String,
      name: r['name'] as String,
      phone: r['phone'] as String,
      outstanding: (r['credit_used'] as num).toDouble(),
      limit: (r['credit_limit'] as num).toDouble(),
      overdue: (r['overdue'] as int) == 1,
    )).toList();
  }

  @override
  Future<CreditCustomerDetail> loadCustomerDetail(String customerId) async {
    await ensureSeedData();
    final rows = await _db.query(customersTable, where: 'id = ?', whereArgs: [customerId], limit: 1);
    if (rows.isEmpty) throw StateError('Customer not found');
    final customer = rows.first;
    final txRows = await _db.query(creditTransactionsTable, where: 'customer_id = ?', whereArgs: [customerId], orderBy: 'created_at DESC');
    return CreditCustomerDetail(
      id: customer['id'] as String,
      name: customer['name'] as String,
      phone: customer['phone'] as String,
      outstanding: (customer['credit_used'] as num).toDouble(),
      limit: (customer['credit_limit'] as num).toDouble(),
      overdue: (customer['overdue'] as int) == 1,
      transactions: txRows.map((r) => CreditTransaction(
        date: DateTime.parse(r['created_at'] as String),
        amount: (r['amount'] as num).toDouble(),
        kind: r['kind'] as String,
      )).toList(),
    );
  }

  @override
  Future<ReportSnapshot> loadReports(ReportRange range) async {
    await ensureSeedData();
    final now = DateTime.now();
    final start = switch (range) {
      ReportRange.today => DateTime(now.year, now.month, now.day),
      ReportRange.week => now.subtract(const Duration(days: 6)),
      ReportRange.month => DateTime(now.year, now.month, 1),
    };
    final sales = await _db.query(salesTable, where: 'created_at >= ?', whereArgs: [start.toIso8601String()], orderBy: 'created_at ASC');
    final points = <String, double>{};
    for (final row in sales) {
      final date = DateTime.parse(row['created_at'] as String);
      final label = range == ReportRange.today ? '${date.hour.toString().padLeft(2, "0")}:00' : '${date.day} ${_monthShort(date.month)}';
      points.update(label, (v) => v + (row['amount'] as num).toDouble(), ifAbsent: () => (row['amount'] as num).toDouble());
    }
    return ReportSnapshot(
      totalRevenue: sales.fold(0.0, (sum, r) => sum + (r['amount'] as num).toDouble()),
      totalTaxCollected: sales.fold(0.0, (sum, r) => sum + (r['amount'] as num).toDouble()) * 0.16,
      totalSalesCount: sales.length,
      averageSaleValue: sales.isEmpty ? 0 : sales.fold(0.0, (sum, r) => sum + (r['amount'] as num).toDouble()) / sales.length,
      points: points.entries.map((e) => ReportPoint(label: e.key, value: e.value)).toList(),
      topSellingItems: [],
    );
  }

  @override
  Future<void> completeSale({required List<CartLine> items, required String paymentMethod, String? customerId}) async {
    await ensureSeedData();
    final saleId = 'sa-${DateTime.now().microsecondsSinceEpoch}';
    final createdAt = DateTime.now().toUtc().toIso8601String();
    final total = items.fold<double>(0, (sum, line) => sum + line.lineTotal);
    
    await _db.transaction((txn) async {
      await txn.insert(salesTable, {
        'id': saleId,
        'item_names': items.map((i) => i.item.name).join(', '),
        'amount': total,
        'payment_method': paymentMethod,
        'customer_id': customerId,
        'created_at': createdAt,
      });
      for (final line in items) {
        await txn.insert(saleLinesTable, line.toMap(saleId));
        await txn.rawUpdate('UPDATE $itemsTable SET quantity = quantity - ? WHERE id = ?', [line.quantity, line.item.id]);
      }
      if (paymentMethod == 'CREDIT' && customerId != null) {
        await txn.rawUpdate('UPDATE $customersTable SET credit_used = credit_used + ?, overdue = CASE WHEN credit_used + ? > credit_limit THEN 1 ELSE overdue END WHERE id = ?', [total, total, customerId]);
        await txn.insert(creditTransactionsTable, {
          'id': 'ct-${DateTime.now().microsecondsSinceEpoch}',
          'customer_id': customerId,
          'kind': 'sale',
          'amount': total,
          'created_at': createdAt,
        });
      }
      await txn.insert(activitiesTable, {
        'id': 'ac-${DateTime.now().microsecondsSinceEpoch}',
        'title': 'Sale completed',
        'subtitle': '${items.length} item(s) • ${AppFormatters.currency(total)}',
        'kind': 'sale',
        'created_at': createdAt,
      });
    });
    // Add mutation queue logic if needed
  }

  @override
  Future<void> restockItem(String itemId, int quantityToAdd) async {
    await ensureSeedData();
    await _db.transaction((txn) async {
      await txn.rawUpdate('UPDATE $itemsTable SET quantity = quantity + ? WHERE id = ?', [quantityToAdd, itemId]);
      final rows = await txn.query(itemsTable, where: 'id = ?', whereArgs: [itemId], limit: 1);
      final itemName = rows.first['name'] as String;
      await txn.insert(activitiesTable, {
        'id': 'ac-${DateTime.now().microsecondsSinceEpoch}',
        'title': 'Stock restocked',
        'subtitle': '$itemName +$quantityToAdd',
        'kind': 'stock',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    });
    await _queueMutation('restock_item', {'itemId': itemId, 'quantityToAdd': quantityToAdd});
  }

  @override
  Future<void> addItem({required String category, required String name, required String unit, required double price, required double vatRate, required int openingStock, String? barcode}) async {
    await ensureSeedData();
    final id = 'it-${DateTime.now().microsecondsSinceEpoch}';
    await _db.insert(itemsTable, {
      'id': id, 'category': category, 'name': name, 'unit': unit, 'price': price, 'quantity': openingStock, 'is_favorite': 0, 'vat_rate': vatRate, 'barcode': barcode,
    });
    await _queueMutation('add_item', {'category': category, 'name': name, 'unit': unit, 'price': price, 'vatRate': vatRate, 'openingStock': openingStock, 'barcode': barcode});
  }

  @override
  Future<void> updateItem({required String itemId, required String category, required String name, required String unit, required double price, required double vatRate, String? barcode}) async {
    await ensureSeedData();
    await _db.update(itemsTable, {
      'category': category, 'name': name, 'unit': unit, 'price': price, 'vat_rate': vatRate, 'barcode': barcode,
    }, where: 'id = ?', whereArgs: [itemId]);
    await _queueMutation('update_item', {'itemId': itemId, 'category': category, 'name': name, 'unit': unit, 'price': price, 'vatRate': vatRate, 'barcode': barcode});
  }

  @override
  Future<void> deleteItem(String itemId) async {
    await ensureSeedData();
    await _db.delete(itemsTable, where: 'id = ?', whereArgs: [itemId]);
    await _queueMutation('delete_item', {'itemId': itemId});
  }

  @override
  Future<void> toggleFavorite(String itemId) async {
    await ensureSeedData();
    final rows = await _db.query(itemsTable, where: 'id = ?', whereArgs: [itemId], limit: 1);
    if (rows.isEmpty) return;
    final current = (rows.first['is_favorite'] as int) == 1;
    await _db.update(itemsTable, {'is_favorite': current ? 0 : 1}, where: 'id = ?', whereArgs: [itemId]);
    await _queueMutation('toggle_favorite', {'itemId': itemId});
  }

  @override
  Future<void> recordCreditPayment({required String customerId, required double amount, required DateTime date}) async {
    await ensureSeedData();
    await _db.transaction((txn) async {
      await txn.rawUpdate('UPDATE $customersTable SET credit_used = MAX(credit_used - ?, 0) WHERE id = ?', [amount, customerId]);
      await txn.insert(creditTransactionsTable, {
        'id': 'ct-${DateTime.now().microsecondsSinceEpoch}',
        'customer_id': customerId,
        'kind': 'payment',
        'amount': amount,
        'created_at': date.toUtc().toIso8601String(),
      });
    });
    await _queueMutation('record_credit_payment', {'customerId': customerId, 'amount': amount, 'date': date.toUtc().toIso8601String()});
  }

  @override
  Future<void> addCustomer({required String name, required String phone, required double creditLimit}) async {
    await ensureSeedData();
    final id = 'cu-${DateTime.now().microsecondsSinceEpoch}';
    await _db.insert(customersTable, {
      'id': id, 'name': name, 'phone': phone, 'credit_limit': creditLimit, 'credit_used': 0.0, 'overdue': 0,
    });
    await _queueMutation('add_customer', {'name': name, 'phone': phone, 'creditLimit': creditLimit});
  }

  Future<double> _creditOutstanding() async {
    final res = await _db.rawQuery('SELECT SUM(credit_used) as total FROM $customersTable');
    return (res.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  Future<int> _itemsSoldOnDay(DateTime day) async {
    final res = await _db.rawQuery('SELECT SUM(quantity) as total FROM $saleLinesTable l JOIN $salesTable s ON l.sale_id = s.id WHERE date(s.created_at) = date(?)', [day.toIso8601String()]);
    return (res.first['total'] as num?)?.toInt() ?? 0;
  }

  bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  String _monthShort(int m) => ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][m-1];
  
  Future<void> _queueMutation(String op, Map<String, dynamic> payload) async {
    if (syncQueueStore != null) {
      await syncQueueStore!.enqueue(operation: op, payload: payload);
      if (onMutated != null) unawaited(onMutated!());
    }
  }
}
