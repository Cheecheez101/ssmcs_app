import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../core/shop_repository.dart';
import '../../data/providers.dart';
import '../../shared/barcode_lookup_sheet.dart';
import '../../shared/empty_state.dart';
import '../dashboard/dashboard_provider.dart';
import '../stock/add_item_screen.dart';
import '../stock/stock_provider.dart';

class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(stockItemsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final dashboardAsync = ref.watch(dashboardProvider);

    return Scaffold(
      appBar: AppBar(
        title: dashboardAsync.when(
          data: (snap) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Inventory'),
              Text(snap.shopName, style: const TextStyle(fontSize: 10, color: Colors.white70)),
            ],
          ),
          loading: () => const Text('Inventory'),
          error: (_, __) => const Text('Inventory'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan Barcode',
            onPressed: () => _openBarcodeLookup(context, ref),
          ),
        ],
      ),
      body: itemsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => EmptyState(
          icon: Icons.error_outline,
          title: 'Inventory error',
          message: err.toString(),
          actionLabel: 'Retry',
          onAction: () => ref.refresh(stockItemsProvider),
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

          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No stock found',
              message: 'Start by adding items to your shop.',
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(stockItemsProvider);
              ref.invalidate(categoriesProvider);
              ref.invalidate(dashboardProvider);
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _InventoryHeader(
                  itemCount: items.length,
                  categoryCount: categories.isEmpty ? categoryKeys.length : categories.length,
                ),
                const SizedBox(height: 16),
                _InventorySectionTitle(
                  title: 'Categories',
                  subtitle: categories.isEmpty ? 'Loaded from local stock items' : null,
                ),
                const SizedBox(height: 8),
                if (categoryKeys.isEmpty)
                  const EmptyState(
                    icon: Icons.category_outlined,
                    title: 'No categories yet',
                    message: 'Add items with categories to organize inventory.',
                  )
                else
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
                _InventorySectionTitle(title: 'Items'),
                const SizedBox(height: 8),
                ...categoryKeys.expand(
                  (category) => [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(category, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                    ...categoryMap[category]!.map(
                      (item) {
                        final bool isLowStock = item.quantity < 5;
                        final bool isOutOfStock = item.quantity <= 0;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Price: ${AppFormatters.currency(item.price)} • ${item.unit}'),
                                if (item.barcode != null && item.barcode!.trim().isNotEmpty)
                                  Text('Barcode: ${item.barcode}', style: const TextStyle(fontSize: 10, color: AppColors.textGrey)),
                                const SizedBox(height: 4),
                                _StockBadge(stock: item.quantity, isLow: isLowStock, isOut: isOutOfStock),
                              ],
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.add_circle_outline, color: AppColors.shopGreen),
                              onPressed: () => _showRestockSheet(context, ref, item),
                            ),
                            onTap: () => _showRestockSheet(context, ref, item),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.shopGreen,
        onPressed: () => _openAddSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add Item'),
      ),
    );
  }

  void _showRestockSheet(BuildContext context, WidgetRef ref, ShopItem item) {
    final controller = TextEditingController();
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Restock ${item.name}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Current stock: ${item.quantity} ${item.unit}', style: const TextStyle(color: AppColors.textGrey)),
            const SizedBox(height: 24),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Quantity to Add', 
                border: OutlineInputBorder(),
                suffixText: 'units',
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.shopGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final qty = int.tryParse(controller.text);
                  if (qty != null && qty > 0) {
          await ref.read(shopRepositoryProvider).restockItem(item.id, qty);
          ref.invalidate(stockItemsProvider);
          ref.invalidate(categoriesProvider);
          ref.invalidate(dashboardProvider);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
                child: const Text('Update Stock', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddSheet(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<bool>(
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
          ref.invalidate(stockItemsProvider);
          ref.invalidate(categoriesProvider);
          ref.invalidate(dashboardProvider);
        },
      ),
    );
  }

  Future<void> _openBarcodeLookup(BuildContext context, WidgetRef ref) async {
    final items = await ref.read(stockItemsProvider.future);
    if (!context.mounted) {
      return;
    }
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
          child: BarcodeLookupSheet(items: items, title: 'Scan or search inventory'),
        ),
      ),
    );
    if (selected != null) {
      _showRestockSheet(context, ref, selected);
    }
  }
}

class _InventoryHeader extends StatelessWidget {
  const _InventoryHeader({
    required this.itemCount,
    required this.categoryCount,
  });

  final int itemCount;
  final int categoryCount;

   @override
   Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderGrey),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Items', style: TextStyle(color: AppColors.textGrey, fontSize: 12)),
                const SizedBox(height: 4),
                Text('$itemCount', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderGrey),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Categories', style: TextStyle(color: AppColors.textGrey, fontSize: 12)),
                const SizedBox(height: 4),
                Text('$categoryCount', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _InventorySectionTitle extends StatelessWidget {
  const _InventorySectionTitle({
    required this.title,
    this.subtitle,
  });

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
          Text(subtitle!, style: const TextStyle(color: AppColors.textGrey, fontSize: 12)),
        ],
      ],
    );
  }
}

class _StockBadge extends StatelessWidget {
  final int stock;
  final bool isLow;
  final bool isOut;

  const _StockBadge({required this.stock, required this.isLow, required this.isOut});

  @override
  Widget build(BuildContext context) {
    Color color = AppColors.shopGreen;
    String label = '$stock in stock';

    if (isOut) {
      color = AppColors.alertRed;
      label = 'Out of stock';
    } else if (isLow) {
      color = Colors.orange;
      label = 'Low stock: $stock left';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}
