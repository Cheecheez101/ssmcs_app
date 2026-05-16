import '../core/shop_repository.dart';
import 'sync_service.dart';
import 'backend_api_client.dart';

class RemoteShopRepository implements ShopRepository, ShopMutationSyncClient {
  RemoteShopRepository({required BackendApiClient client}) : _client = client;

  final BackendApiClient _client;

  Map<String, dynamic>? _dashboardCache;

  @override
  Future<void> ensureSeedData() async {}

  @override
  Future<String> loadShopName() async {
    final dashboard = await _loadDashboardJson();
    return dashboard['shop_name'] as String? ?? 'SSMCS';
  }

  @override
  Future<void> updateShopName(String name) async {
    await _client.putJson('/shop/name', data: <String, dynamic>{'name': name});
    _dashboardCache = null;
  }

  @override
  Future<List<String>> loadCategories() async {
    final categories = await _client.getList('/inventory/categories');
    return categories
        .map((entry) => entry.toString())
        .where((value) => value.trim().isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<List<ShopItem>> loadItems() async {
    final items = await _client.getList('/inventory/items');
    return items.map((entry) => _itemFromJson(entry as Map<String, dynamic>)).toList();
  }

  @override
  Future<ShopItem?> findItemByBarcode(String barcode) async {
    try {
      final items = await loadItems();
      for (final item in items) {
        if (item.barcode == barcode) return item;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<DashboardSnapshot> loadDashboard() async {
    final dashboard = await _loadDashboardJson(forceRefresh: true);
    return _dashboardFromJson(dashboard);
  }

  @override
  Future<List<SaleSummary>> loadRecentSales({int limit = 5}) async {
    final dashboard = await _loadDashboardJson();
    final recentSales = (dashboard['recent_sales'] as List<dynamic>? ?? const <dynamic>[]);
    return recentSales.take(limit).map((entry) => _saleSummaryFromJson(entry as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<ActivityEntry>> loadRecentActivity({int limit = 5}) async {
    final dashboard = await _loadDashboardJson();
    final entries = (dashboard['recent_activity'] as List<dynamic>? ?? const <dynamic>[]);
    return entries.take(limit).map((entry) => _activityFromJson(entry as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<CreditCustomerSummary>> loadCustomers() async {
    final customers = await _client.getList('/credit/customers');
    return customers.map((entry) => _customerFromJson(entry as Map<String, dynamic>)).toList();
  }

  @override
  Future<CreditCustomerDetail> loadCustomerDetail(String customerId) async {
    final detail = await _client.getJson('/credit/customers/$customerId');
    return _customerDetailFromJson(detail);
  }

  @override
  Future<ReportSnapshot> loadReports(ReportRange range) async {
    final report = await _client.getJson(
      '/analytics/reports',
      queryParameters: <String, dynamic>{'range': _rangeToQuery(range)},
    );
    return _reportFromJson(report);
  }

  @override
  Future<void> completeSale({
    required List<CartLine> items,
    required String paymentMethod,
    String? customerId,
  }) async {
    final response = await _client.postJson(
      '/sales',
      data: <String, dynamic>{
        'customer_id': customerId,
        'payment_method': _normalizePaymentMethod(paymentMethod),
        'items': items
            .map(
              (line) => <String, dynamic>{
                'sku': line.item.id,
                'quantity': line.quantity,
                'unit_price': line.item.price,
              },
            )
            .toList(),
      },
      headers: <String, dynamic>{
        'Idempotency-Key': 'sale-${DateTime.now().microsecondsSinceEpoch}',
      },
    );
    if (response.isEmpty) {
      return;
    }
    _dashboardCache = null;
  }

  @override
  Future<void> restockItem(String itemId, int quantityToAdd) async {
    await _client.postJson('/inventory/items/$itemId/restock', data: <String, dynamic>{'quantity_to_add': quantityToAdd});
    _dashboardCache = null;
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
    await _client.postJson(
      '/inventory/items',
      data: <String, dynamic>{
        'category': category,
        'name': name,
        'unit': unit,
        'price': price,
        'vat_rate': vatRate,
        'opening_stock': openingStock,
        'is_favorite': false,
        'barcode': barcode,
      },
    );
    _dashboardCache = null;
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
    await _client.putJson(
      '/inventory/items/$itemId',
      data: <String, dynamic>{
        'category': category,
        'name': name,
        'unit': unit,
        'price': price,
        'vat_rate': vatRate,
        'is_favorite': false,
        'barcode': barcode,
      },
    );
    _dashboardCache = null;
  }

  @override
  Future<void> deleteItem(String itemId) async {
    await _client.deleteJson('/inventory/items/$itemId');
    _dashboardCache = null;
  }

  @override
  Future<void> toggleFavorite(String itemId) async {
    await _client.postJson('/inventory/items/$itemId/favorite');
    _dashboardCache = null;
  }

  @override
  Future<void> recordCreditPayment({
    required String customerId,
    required double amount,
    required DateTime date,
  }) async {
    await _client.postJson(
      '/credit/payments',
      data: <String, dynamic>{
        'customer_id': customerId,
        'amount': amount,
        'date': date.toUtc().toIso8601String(),
      },
    );
    _dashboardCache = null;
  }

  @override
  Future<void> addCustomer({
    required String name,
    required String phone,
    required double creditLimit,
  }) async {
    await _client.postJson(
      '/credit/customers',
      data: <String, dynamic>{
        'name': name,
        'phone': phone,
        'credit_limit': creditLimit,
      },
    );
    _dashboardCache = null;
  }

  Future<Map<String, dynamic>> _loadDashboardJson({bool forceRefresh = false}) async {
    if (!forceRefresh && _dashboardCache != null) {
      return _dashboardCache!;
    }
    _dashboardCache = await _client.getJson('/analytics/dashboard');
    return _dashboardCache!;
  }

  DashboardSnapshot _dashboardFromJson(Map<String, dynamic> json) {
    return DashboardSnapshot(
      shopName: json['shop_name'] as String? ?? 'SSMCS',
      today: DateTime.parse(json['today'] as String),
      revenueToday: (json['revenue_today'] as num?)?.toDouble() ?? 0,
      revenueYesterday: (json['revenue_yesterday'] as num?)?.toDouble() ?? 0,
      salesToday: (json['sales_today'] as num?)?.toInt() ?? 0,
      itemsSoldToday: (json['items_sold_today'] as num?)?.toInt() ?? 0,
      creditOutstanding: (json['credit_outstanding'] as num?)?.toDouble() ?? 0,
      lowStockItems: (json['low_stock_items'] as List<dynamic>? ?? const <dynamic>[])
          .map((entry) => _lowStockFromJson(entry as Map<String, dynamic>))
          .toList(),
      recentSales: (json['recent_sales'] as List<dynamic>? ?? const <dynamic>[])
          .map((entry) => _saleSummaryFromJson(entry as Map<String, dynamic>))
          .toList(),
      recentActivity: (json['recent_activity'] as List<dynamic>? ?? const <dynamic>[])
          .map((entry) => _activityFromJson(entry as Map<String, dynamic>))
          .toList(),
    );
  }

  ReportSnapshot _reportFromJson(Map<String, dynamic> json) {
    return ReportSnapshot(
      totalRevenue: (json['total_revenue'] as num?)?.toDouble() ?? 0,
      totalTaxCollected: (json['total_tax_collected'] as num?)?.toDouble() ?? 0,
      totalSalesCount: (json['total_sales_count'] as num?)?.toInt() ?? 0,
      averageSaleValue: (json['average_sale_value'] as num?)?.toDouble() ?? 0,
      points: (json['points'] as List<dynamic>? ?? const <dynamic>[])
          .map((entry) => _pointFromJson(entry as Map<String, dynamic>))
          .toList(),
      topSellingItems: (json['top_selling_items'] as List<dynamic>? ?? const <dynamic>[])
          .map((entry) => _topItemFromJson(entry as Map<String, dynamic>))
          .toList(),
      categoryTotals: (json['category_totals'] as List<dynamic>? ?? const <dynamic>[])
          .map((entry) => _pointFromJson(entry as Map<String, dynamic>))
          .toList(),
      brandTotals: (json['brand_totals'] as List<dynamic>? ?? const <dynamic>[])
          .map((entry) => _pointFromJson(entry as Map<String, dynamic>))
          .toList(),
    );
  }

  ShopItem _itemFromJson(Map<String, dynamic> json) {
    return ShopItem(
      id: json['id'] as String,
      category: json['category'] as String? ?? '',
      name: json['name'] as String,
      unit: json['unit'] as String,
      price: (json['price'] as num).toDouble(),
      quantity: (json['quantity'] as num).toInt(),
      isFavorite: json['is_favorite'] as bool? ?? false,
      vatRate: (json['vat_rate'] as num?)?.toDouble() ?? 16,
      barcode: json['barcode'] as String?,
    );
  }

  LowStockItem _lowStockFromJson(Map<String, dynamic> json) {
    return LowStockItem(
      name: json['name'] as String,
      quantity: (json['quantity'] as num).toInt(),
    );
  }

  SaleSummary _saleSummaryFromJson(Map<String, dynamic> json) {
    return SaleSummary(
      id: json['id'] as String,
      itemNames: json['item_names'] as String,
      amount: (json['amount'] as num).toDouble(),
      paymentMethod: json['payment_method'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  ActivityEntry _activityFromJson(Map<String, dynamic> json) {
    return ActivityEntry(
      title: json['title'] as String,
      subtitle: json['subtitle'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      kind: json['kind'] as String,
    );
  }

  CreditCustomerSummary _customerFromJson(Map<String, dynamic> json) {
    return CreditCustomerSummary(
      id: json['id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String,
      outstanding: (json['outstanding'] as num).toDouble(),
      limit: (json['limit'] as num).toDouble(),
      overdue: json['overdue'] as bool? ?? false,
    );
  }

  CreditCustomerDetail _customerDetailFromJson(Map<String, dynamic> json) {
    return CreditCustomerDetail(
      id: json['id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String,
      outstanding: (json['outstanding'] as num).toDouble(),
      limit: (json['limit'] as num).toDouble(),
      overdue: json['overdue'] as bool? ?? false,
      transactions: (json['transactions'] as List<dynamic>? ?? const <dynamic>[])
          .map(
            (entry) => CreditTransaction(
              date: DateTime.parse((entry as Map<String, dynamic>)['date'] as String),
              amount: (entry['amount'] as num).toDouble(),
              kind: entry['kind'] as String,
            ),
          )
          .toList(),
    );
  }

  ReportPoint _pointFromJson(Map<String, dynamic> json) {
    return ReportPoint(
      label: json['label'] as String,
      value: (json['value'] as num).toDouble(),
    );
  }

  ReportTopItem _topItemFromJson(Map<String, dynamic> json) {
    return ReportTopItem(
      name: json['name'] as String,
      units: (json['units'] as num).toInt(),
    );
  }

  String _normalizePaymentMethod(String paymentMethod) {
    return switch (paymentMethod.toUpperCase()) {
      'MPESA' => 'mpesa',
      'CREDIT' => 'credit',
      _ => 'cash',
    };
  }

  String _rangeToQuery(ReportRange range) {
    return switch (range) {
      ReportRange.today => 'today',
      ReportRange.week => 'week',
      ReportRange.month => 'month',
    };
  }
}
