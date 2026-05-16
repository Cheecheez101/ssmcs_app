import 'package:ssmcs_app/core/app_theme.dart';
import 'package:ssmcs_app/core/shop_repository.dart';
import 'package:ssmcs_app/data/dead_letter_store.dart';
import 'package:ssmcs_app/data/local_db.dart';
import 'package:ssmcs_app/data/sync_service.dart';

class FakeShopRepository implements ShopRepository {
  FakeShopRepository() {
    _items.addAll(<ShopItem>[
      const ShopItem(id: 'it-1', category: 'Sugar', name: 'Sugar 1kg', unit: 'kg', price: 180, quantity: 3, isFavorite: true, vatRate: 16),
      const ShopItem(id: 'it-2', category: 'Maize Flour', name: 'Maize Flour', unit: 'kg', price: 145, quantity: 12, isFavorite: true, vatRate: 16),
      const ShopItem(id: 'it-3', category: 'Cooking Oil', name: 'Cooking Oil 1L', unit: 'pcs', price: 320, quantity: 4, isFavorite: true, vatRate: 16),
      const ShopItem(id: 'it-4', category: 'Soft Drinks', name: 'Soda 500ml', unit: 'pcs', price: 50, quantity: 25, isFavorite: false, vatRate: 16),
    ]);
    _customers.addAll(<CreditCustomerSummary>[
      const CreditCustomerSummary(id: 'cu-1', name: 'Amina Hassan', phone: '0712 000 111', outstanding: 1800, limit: 5000, overdue: false),
      const CreditCustomerSummary(id: 'cu-2', name: 'John Kariuki', phone: '0722 123 456', outstanding: 3400, limit: 3000, overdue: true),
    ]);
    _recentSales.addAll(<SaleSummary>[
      SaleSummary(id: 'sa-1', itemNames: 'Sugar 1kg, Milk 500ml', amount: 245, paymentMethod: 'CASH', createdAt: _today.add(const Duration(hours: 8, minutes: 12))),
      SaleSummary(id: 'sa-2', itemNames: 'Cooking Oil 1L', amount: 320, paymentMethod: 'MPESA', createdAt: _today.add(const Duration(hours: 10, minutes: 5))),
      SaleSummary(id: 'sa-3', itemNames: 'Maize Flour, Bread Loaf', amount: 215, paymentMethod: 'CREDIT', createdAt: _today.subtract(const Duration(days: 1, hours: 2))),
    ]);
    _activities.addAll(<ActivityEntry>[
      ActivityEntry(title: 'Sale completed', subtitle: 'KES 245.00 cash sale recorded', createdAt: _today.add(const Duration(hours: 8, minutes: 12)), kind: 'sale'),
      ActivityEntry(title: 'Stock adjusted', subtitle: 'Cooking Oil 1L restocked', createdAt: _today.add(const Duration(hours: 9, minutes: 30)), kind: 'stock'),
    ]);
    _customerDetails['cu-1'] = CreditCustomerDetail(
      id: 'cu-1',
      name: 'Amina Hassan',
      phone: '0712 000 111',
      outstanding: 1800,
      limit: 5000,
      overdue: false,
      transactions: <CreditTransaction>[
        CreditTransaction(date: _today.subtract(const Duration(days: 1)), amount: 1800, kind: 'sale'),
      ],
    );
    _customerDetails['cu-2'] = CreditCustomerDetail(
      id: 'cu-2',
      name: 'John Kariuki',
      phone: '0722 123 456',
      outstanding: 3400,
      limit: 3000,
      overdue: true,
      transactions: <CreditTransaction>[
        CreditTransaction(date: _today.subtract(const Duration(days: 1)), amount: 215, kind: 'sale'),
        CreditTransaction(date: _today, amount: 300, kind: 'payment'),
      ],
    );
  }

  static final DateTime _today = DateTime(2026, 5, 7, 10, 0);

  final List<ShopItem> _items = <ShopItem>[];
  final List<CreditCustomerSummary> _customers = <CreditCustomerSummary>[];
  final List<SaleSummary> _recentSales = <SaleSummary>[];
  final List<ActivityEntry> _activities = <ActivityEntry>[];
  final Map<String, CreditCustomerDetail> _customerDetails = <String, CreditCustomerDetail>{};
  String _shopName = 'Kisumu Mart';

  @override
  Future<void> ensureSeedData() async {}

  @override
  Future<String> loadShopName() async => _shopName;

  @override
  Future<void> updateShopName(String name) async {
    _shopName = name;
  }

  @override
  Future<List<String>> loadCategories() async {
    return _items.map((item) => item.category).where((value) => value.trim().isNotEmpty).toSet().toList()..sort();
  }

  @override
  Future<List<ShopItem>> loadItems() async => List<ShopItem>.unmodifiable(_items);

  @override
  Future<DashboardSnapshot> loadDashboard() async {
    final revenueToday = _recentSales.where((sale) => _sameDay(sale.createdAt, _today)).fold<double>(0, (sum, sale) => sum + sale.amount);
    final revenueYesterday = _recentSales.where((sale) => _sameDay(sale.createdAt, _today.subtract(const Duration(days: 1)))).fold<double>(0, (sum, sale) => sum + sale.amount);
    return DashboardSnapshot(
      shopName: 'Kisumu Mart',
      today: _today,
      revenueToday: revenueToday,
      revenueYesterday: revenueYesterday,
      salesToday: _recentSales.where((sale) => _sameDay(sale.createdAt, _today)).length,
      itemsSoldToday: 7,
      creditOutstanding: _customers.fold<double>(0, (sum, customer) => sum + customer.outstanding),
      lowStockItems: _items.where((item) => item.quantity < 5).map((item) => LowStockItem(name: item.name, quantity: item.quantity)).toList(),
      recentSales: _recentSales,
      recentActivity: _activities,
    );
  }

  @override
  Future<List<SaleSummary>> loadRecentSales({int limit = 5}) async => _recentSales.take(limit).toList(growable: false);

  @override
  Future<List<ActivityEntry>> loadRecentActivity({int limit = 5}) async => _activities.take(limit).toList(growable: false);

  @override
  Future<List<CreditCustomerSummary>> loadCustomers() async => List<CreditCustomerSummary>.unmodifiable(_customers);

  @override
  Future<CreditCustomerDetail> loadCustomerDetail(String customerId) async => _customerDetails[customerId]!;

  @override
  Future<ReportSnapshot> loadReports(ReportRange range) async {
    final points = <ReportPoint>[
      const ReportPoint(label: 'Mon', value: 100),
      const ReportPoint(label: 'Tue', value: 150),
      const ReportPoint(label: 'Wed', value: 90),
    ];
    return ReportSnapshot(
      totalRevenue: 3400,
      totalTaxCollected: 544,
      totalSalesCount: 12,
      averageSaleValue: 283.33,
      points: points,
      topSellingItems: const <ReportTopItem>[
        ReportTopItem(name: 'Sugar 1kg', units: 9),
        ReportTopItem(name: 'Cooking Oil 1L', units: 7),
      ],
    );
  }

  @override
  Future<void> completeSale({
    required List<CartLine> items,
    required String paymentMethod,
    String? customerId,
  }) async {
    final total = items.fold<double>(0, (sum, line) => sum + line.lineTotal);
    _recentSales.insert(0, SaleSummary(id: 'sa-${_recentSales.length + 1}', itemNames: items.map((line) => line.item.name).join(', '), amount: total, paymentMethod: paymentMethod, createdAt: _today));
    _activities.insert(0, ActivityEntry(title: 'Sale completed', subtitle: AppFormatters.currency(total), createdAt: _today, kind: 'sale'));
    for (final line in items) {
      final index = _items.indexWhere((item) => item.id == line.item.id);
      if (index != -1) {
        final item = _items[index];
        _items[index] = ShopItem(
          id: item.id,
          category: item.category,
          name: item.name,
          unit: item.unit,
          price: item.price,
          quantity: item.quantity - line.quantity,
          isFavorite: item.isFavorite,
          vatRate: item.vatRate,
        );
      }
    }
  }

  @override
  Future<void> restockItem(String itemId, int quantityToAdd) async {
    final index = _items.indexWhere((item) => item.id == itemId);
    if (index == -1) {
      return;
    }
    final item = _items[index];
    _items[index] = ShopItem(
      id: item.id,
      category: item.category,
      name: item.name,
      unit: item.unit,
      price: item.price,
      quantity: item.quantity + quantityToAdd,
      isFavorite: item.isFavorite,
      vatRate: item.vatRate,
    );
  }

  @override
  Future<void> addItem({
    required String category,
    required String name,
    required String unit,
    required double price,
    required double vatRate,
    required int openingStock,
    String? barcode,
  }) async {
    _items.add(ShopItem(
      id: 'new-${_items.length}',
      category: category,
      name: name,
      unit: unit,
      price: price,
      quantity: openingStock,
      isFavorite: false,
      vatRate: vatRate,
      barcode: barcode,
    ));
  }

  @override
  Future<void> updateItem({
    required String itemId,
    required String category,
    required String name,
    required String unit,
    required double price,
    required double vatRate,
    String? barcode,
  }) async {
    final index = _items.indexWhere((item) => item.id == itemId);
    if (index == -1) {
      return;
    }
    final item = _items[index];
    _items[index] = ShopItem(
      id: item.id,
      category: category,
      name: name,
      unit: item.unit,
      price: price,
      quantity: item.quantity,
      isFavorite: item.isFavorite,
      vatRate: vatRate,
      barcode: barcode ?? item.barcode,
    );
  }

  @override
  Future<void> toggleFavorite(String itemId) async {
    final index = _items.indexWhere((item) => item.id == itemId);
    if (index == -1) {
      return;
    }
    final item = _items[index];
    _items[index] = ShopItem(
      id: item.id,
      category: item.category,
      name: item.name,
      unit: item.unit,
      price: item.price,
      quantity: item.quantity,
      isFavorite: !item.isFavorite,
      vatRate: item.vatRate,
    );
  }

  @override
  Future<void> deleteItem(String itemId) async {
    _items.removeWhere((item) => item.id == itemId);
  }

  @override
  Future<void> recordCreditPayment({
    required String customerId,
    required double amount,
    required DateTime date,
  }) async {
    final index = _customers.indexWhere((customer) => customer.id == customerId);
    if (index == -1) {
      return;
    }
    final customer = _customers[index];
    _customers[index] = CreditCustomerSummary(
      id: customer.id,
      name: customer.name,
      phone: customer.phone,
      outstanding: (customer.outstanding - amount).clamp(0, customer.outstanding),
      limit: customer.limit,
      overdue: false,
    );
    final detail = _customerDetails[customerId];
    if (detail != null) {
      _customerDetails[customerId] = CreditCustomerDetail(
        id: detail.id,
        name: detail.name,
        phone: detail.phone,
        outstanding: (detail.outstanding - amount).clamp(0, detail.outstanding),
        limit: detail.limit,
        overdue: false,
        transactions: <CreditTransaction>[CreditTransaction(date: date, amount: amount, kind: 'payment'), ...detail.transactions],
      );
    }
  }

  @override
  Future<void> addCustomer({
    required String name,
    required String phone,
    required double creditLimit,
  }) async {
    final id = 'cu-${_customers.length + 1}';
    final summary = CreditCustomerSummary(
      id: id,
      name: name,
      phone: phone,
      outstanding: 0,
      limit: creditLimit,
      overdue: false,
    );
    _customers.add(summary);
    _customerDetails[id] = CreditCustomerDetail(
      id: id,
      name: name,
      phone: phone,
      outstanding: 0,
      limit: creditLimit,
      overdue: false,
      transactions: <CreditTransaction>[],
    );
  }

  @override
  Future<ShopItem?> findItemByBarcode(String barcode) async {
    for (final item in _items) {
      if (item.barcode == barcode) {
        return item;
      }
    }
    return null;
  }

  bool _sameDay(DateTime left, DateTime right) => left.year == right.year && left.month == right.month && left.day == right.day;
}

class NoopSyncApiClient implements SyncApiClient {
  @override
  Future<List<SyncAck>> uploadBatch(List<PendingSyncSale> records) async => <SyncAck>[];
}

class NoopLocalDb implements LocalDb {
  @override
  Future<void> deletePendingSale(String clientRecordId) async {}

  @override
  Future<List<PendingSyncSale>> fetchPendingSales({int limit = 50}) async => <PendingSyncSale>[];

  @override
  Future<void> incrementRetry(String clientRecordId) async {}

  @override
  Future<void> moveToConflictQueue(String clientRecordId, String reason) async {}

  @override
  Future<void> savePendingSale(PendingSyncSale sale) async {}

  @override
  Future<void> saveSyncedSale(SyncedSale sale) async {}

  @override
  Future<int> countPending() async => 0;

  @override
  Future<int> countSynced() async => 0;

  @override
  Future<void> queueForKra(KraOutboxEntry entry) async {}

  @override
  Future<List<KraOutboxEntry>> fetchKraOutbox({int limit = 10}) async => <KraOutboxEntry>[];

  @override
  Future<void> updateKraStatus(String serverSaleId, String status, {String? error}) async {}
}

class NoopDeadLetterStore implements DeadLetterStore {
  @override
  Future<int> count() async => 0;

  @override
  Future<void> delete(int id) async {}

  @override
  Future<List<DeadLetterEntry>> fetchAll({int limit = 100}) async => <DeadLetterEntry>[];

  @override
  Future<void> insert(DeadLetterEntry entry) async {}
}

class NoopConflictStore implements ConflictQueueStore {
  @override
  Future<void> insert({
    required String clientRecordId,
    required String payloadJson,
    required String reason,
  }) async {}
}

final noopSyncService = SyncService(
  apiClient: NoopSyncApiClient(),
  localDb: NoopLocalDb(),
  deadLetterStore: NoopDeadLetterStore(),
  conflictQueueStore: NoopConflictStore(),
);
