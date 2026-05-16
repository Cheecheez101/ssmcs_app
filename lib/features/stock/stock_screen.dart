import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/shop_repository.dart';
import '../../data/providers.dart';
import '../../shared/barcode_lookup_sheet.dart';
import '../../shared/empty_state.dart';
import '../../shared/logout_menu_button.dart';
import '../auth/auth_provider.dart';
import '../dashboard/dashboard_provider.dart';
import 'add_item_screen.dart';
import 'restock_sheet.dart';
import 'stock_provider.dart';

class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key, this.initialFilter});

  final String? initialFilter;

  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialFilter != null) {
      _search.text = widget.initialFilter!;
      _query = widget.initialFilter!;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _refreshStock() {
    ref.invalidate(stockItemsProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(dashboardProvider);
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(stockItemsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final user = ref.watch(authControllerProvider).user;
    final canManageStock = user?.role == AppRole.owner || user?.role == AppRole.manager;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock'),
        actions: [
          IconButton(
            onPressed: () => _openBarcodeLookup(context),
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan Barcode',
          ),
          if (canManageStock)
            IconButton(
              onPressed: () => _openAddSheet(context),
              icon: const Icon(Icons.add),
              tooltip: 'Add Item',
            ),
          const LogoutMenuButton(),
        ],
      ),
      body: SafeArea(
        child: itemsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyState(
            icon: Icons.error_outline,
            title: 'Stock unavailable',
            message: error.toString(),
            actionLabel: 'Retry',
            onAction: _refreshStock,
          ),
          data: (items) {
            final categories = categoriesAsync.maybeWhen(
              data: (value) => value,
              loading: () => const <String>[],
              error: (_, __) => const <String>[],
              orElse: () => const <String>[],
            );
            
            final categoryMap = <String, List<ShopItem>>{};
            for (final item in items) {
              final category = item.category.trim().isEmpty ? 'Uncategorized' : item.category.trim();
              categoryMap.putIfAbsent(category, () => <ShopItem>[]).add(item);
            }
            final categoryKeys = categoryMap.keys.toList()..sort();
            
            final filtered = items.where((item) {
              final query = _query.trim().toLowerCase();
              if (query.isEmpty) return true;
              return item.name.toLowerCase().contains(query) || 
                     item.category.toLowerCase().contains(query) ||
                     (item.barcode?.toLowerCase().contains(query) ?? false);
            }).toList();
            
            final filteredMap = <String, List<ShopItem>>{};
            for (final item in filtered) {
              final category = item.category.trim().isEmpty ? 'Uncategorized' : item.category.trim();
              filteredMap.putIfAbsent(category, () => <ShopItem>[]).add(item);
            }
            final filteredKeys = filteredMap.keys.toList()..sort();

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _search,
                          onChanged: (value) => setState(() => _query = value),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.qr_code_scanner, color: AppColors.shopGreen),
                              onPressed: () => _openBarcodeLookup(context),
                            ),
                            hintText: 'Search stock',
                            filled: true,
                            fillColor: AppColors.cardGrey,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      if (canManageStock) ...[
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 120,
                          height: 48,
                          child: FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: AppColors.shopGreen),
                            onPressed: () => _openAddSheet(context),
                            child: const Text('+ Add Item'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _StockSummary(
                    itemCount: items.length,
                    categoryCount: categories.isEmpty ? categoryKeys.length : categories.length,
                  ),
                ),
                const SizedBox(height: 12),
                if (categoryKeys.isEmpty)
                  const Expanded(
                    child: EmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'No stock found',
                      message: 'Add items to start building your inventory.',
                    ),
                  )
                else if (filtered.isEmpty)
                  const Expanded(
                    child: EmptyState(
                      icon: Icons.search_off,
                      title: 'No items found',
                      message: 'Try a different search or clear the filter.',
                    ),
                  )
                else
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      children: [
                        _SectionHeader(
                          title: 'Categories',
                          subtitle: categories.isEmpty ? 'Loaded from local stock items' : null,
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 40,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: categoryKeys.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final category = categoryKeys[index];
                              return Chip(label: Text('$category (${categoryMap[category]!.length})'));
                            },
                          ),
                        ),
                        const SizedBox(height: 16),
                        _SectionHeader(title: 'Items'),
                        const SizedBox(height: 8),
                        ...filteredKeys.expand(
                          (category) => [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(category, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            ),
                            ...filteredMap[category]!.map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _StockItemTile(
                                  item: item,
                                  onTap: () => _openEditSheet(context, item),
                                  onRestock: () => _openRestockSheet(context, item),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _openRestockSheet(BuildContext context, ShopItem item) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => RestockSheet(
        item: item,
        onConfirm: (quantity) async {
          await ref.read(shopRepositoryProvider).restockItem(item.id, quantity);
          _refreshStock();
        },
      ),
    );
    if (result == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Item restocked')));
    }
  }

  Future<void> _openAddSheet(BuildContext context) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => AddItemSheet(
        onSubmit: ({
          required String category,
          required String name,
          required String unit,
          required double price,
          required double vatRate,
          required int openingStock,
          String? barcode,
        }) async {
          await ref.read(shopRepositoryProvider).addItem(
                category: category,
                name: name,
                unit: unit,
                price: price,
                vatRate: vatRate,
                openingStock: openingStock,
                barcode: barcode,
              );
        },
      ),
    );
    if (result == true) {
      _refreshStock();
    }
  }

  Future<void> _openEditSheet(BuildContext context, ShopItem item) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => AddItemSheet(
        item: item,
        onSubmit: ({
          required String category,
          required String name,
          required String unit,
          required double price,
          required double vatRate,
          required int openingStock,
          String? barcode,
        }) async {
          await ref.read(shopRepositoryProvider).updateItem(
                itemId: item.id,
                category: category,
                name: name,
                unit: unit,
                price: price,
                vatRate: vatRate,
                barcode: barcode,
              );
        },
      ),
    );
    if (result == true) {
      _refreshStock();
    }
  }

  Future<void> _openBarcodeLookup(BuildContext context) async {
    final items = await ref.read(stockItemsProvider.future);
    if (!context.mounted) return;

    final selected = await showModalBottomSheet<ShopItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.55,
        maxChildSize: 0.95,
        builder: (context, controller) => SingleChildScrollView(
          controller: controller,
          child: BarcodeLookupSheet(items: items, title: 'Scan or search stock'),
        ),
      ),
    );
    if (selected != null) {
      await _openEditSheet(context, selected);
    }
  }
}

class _StockSummary extends StatelessWidget {
  const _StockSummary({required this.itemCount, required this.categoryCount});

  final int itemCount;
  final int categoryCount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _SummaryCard(label: 'Items', value: itemCount.toString()),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SummaryCard(label: 'Categories', value: categoryCount.toString()),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardGrey,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderGrey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
        ],
      ],
    );
  }
}

class _StockItemTile extends StatelessWidget {
  const _StockItemTile({
    required this.item,
    required this.onTap,
    required this.onRestock,
  });

  final ShopItem item;
  final VoidCallback onTap;
  final VoidCallback onRestock;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) > 0) {
          onRestock();
        }
      },
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cardGrey,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderGrey),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                      item.category.isEmpty ? 'Uncategorized' : item.category,
                      style: const TextStyle(color: AppColors.textGrey, fontSize: 11, fontStyle: FontStyle.italic),
                    ),
                    const SizedBox(height: 2),
                    Text('${item.unit} • ${AppFormatters.currency(item.price)}', style: const TextStyle(color: AppColors.textGrey, fontSize: 11)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    item.quantity.toString(),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: item.quantity < 5 ? AppColors.alertRed : Colors.black,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(AppFormatters.currency(item.price), style: const TextStyle(color: AppColors.textGrey)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
