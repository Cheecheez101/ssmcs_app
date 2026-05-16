import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/router.dart';
import '../../core/shop_repository.dart';
import '../../data/providers.dart';
import '../../shared/empty_state.dart';
import '../dashboard/dashboard_provider.dart';
import '../reports/reports_provider.dart';
import '../credit/add_customer_sheet.dart';
import '../../shared/barcode_lookup_sheet.dart';
import 'cart_widget.dart';
import 'payment_method_sheet.dart';
import 'sale_provider.dart';
import '../credit/credit_provider.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _handleAddItem(ShopItem item) {
    final success = ref.read(cartProvider.notifier).addItem(item);
    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${item.name} is out of stock or limit reached'),
          backgroundColor: AppColors.alertRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(availableItemsProvider);
    final cart = ref.watch(cartProvider);
    final total = cart.fold<double>(0, (sum, line) => sum + line.lineTotal);
    
    // Watch shop info for the title
    final dashboardAsync = ref.watch(dashboardProvider);

    return Scaffold(
      appBar: AppBar(
        title: dashboardAsync.when(
          data: (snap) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(snap.shopName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Text('Terminal Active • eTIMS Ready', style: TextStyle(fontSize: 10, color: AppColors.shopGreen)),
            ],
          ),
          loading: () => const Text('Loading Shop...'),
          error: (_, __) => const Text('New Sale'),
        ),
        actions: [
          IconButton(
            onPressed: () => _openBarcodeLookup(context),
            icon: const Icon(Icons.search),
            tooltip: 'Search Items',
          ),
          IconButton(
            onPressed: () => _openBarcodeLookup(context, title: 'Scan barcode'),
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan Barcode',
          ),
          IconButton(
            onPressed: () => ref.invalidate(availableItemsProvider),
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Items',
          ),
        ],
      ),
      body: SafeArea(
        child: itemsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyState(
            icon: Icons.error_outline,
            title: 'Items unavailable',
            message: error.toString(),
            actionLabel: 'Retry',
            onAction: () => ref.refresh(availableItemsProvider),
          ),
          data: (items) {
            final filtered = items.where((item) {
              final query = _query.toLowerCase();
              final category = item.category.isEmpty ? item.name : item.category;
              return item.name.toLowerCase().contains(query) || category.toLowerCase().contains(query);
            }).toList();
            final favorites = filtered.where((item) => item.isFavorite).toList();
            final gridItems = favorites.isNotEmpty ? favorites : filtered.take(6).toList();
            
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _search,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.qr_code_scanner, color: AppColors.shopGreen),
                        onPressed: () => _openBarcodeLookup(context, title: 'Scan barcode'),
                      ),
                      hintText: 'Search items or scan...',
                      filled: true,
                      fillColor: AppColors.cardGrey,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    ),
                  ),
                ),

                if (gridItems.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Quick Picks', style: Theme.of(context).textTheme.titleSmall?.copyWith(color: AppColors.textGrey)),
                    ),
                  ),
                  SizedBox(
                    height: 100,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: gridItems.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final item = gridItems[index];
                        return _QuickPickCard(
                          item: item,
                          onTap: () => _handleAddItem(item),
                        );
                      },
                    ),
                  ),
                ],
                
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Current Cart', style: Theme.of(context).textTheme.titleMedium),
                      if (cart.isNotEmpty)
                        TextButton(
                          onPressed: () => ref.read(cartProvider.notifier).clear(),
                          child: const Text('Clear', style: TextStyle(color: AppColors.alertRed)),
                        ),
                    ],
                  ),
                ),
                
                Expanded(
                  child: cart.isEmpty
                      ? const EmptyState(
                          icon: Icons.shopping_cart_outlined,
                          title: 'Cart is empty',
                          message: 'Add items from search or quick picks.',
                        )
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: CartWidget(
                            lines: cart,
                            onIncrement: (itemId) {
                              final success = ref.read(cartProvider.notifier).increment(itemId);
                              if (!success && mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Stock limit reached for this item'),
                                    backgroundColor: AppColors.alertRed,
                                  ),
                                );
                              }
                            },
                            onDecrement: (itemId) => ref.read(cartProvider.notifier).decrement(itemId),
                            onRemove: (itemId) => ref.read(cartProvider.notifier).remove(itemId),
                          ),
                        ),
                ),
                
                _CheckoutBottomBar(
                  total: total,
                  onCheckout: (method) async {
                    if (method == 'CREDIT') {
                      final customer = await _pickCustomer(context);
                      if (customer != null) {
                        _openConfirmation(context, 'CREDIT', cart, customerId: customer.id);
                      }
                    } else {
                      _openConfirmation(context, method, cart);
                    }
                  },
                  isEnabled: cart.isNotEmpty,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _openConfirmation(
    BuildContext context,
    String paymentMethod,
    List<CartLine> cart, {
    String? customerId,
  }) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) {
        return PaymentMethodSheet(
          items: cart,
          paymentMethod: paymentMethod,
          onComplete: () async {
            await ref.read(shopRepositoryProvider).completeSale(
                  items: cart,
                  paymentMethod: paymentMethod,
                  customerId: customerId,
                );
            // Trigger sync for KRA/eTIMS immediately
            await ref.read(syncServiceProvider).runSyncLoop();
            
            ref.read(cartProvider.notifier).clear();
            ref.read(shellTabIndexProvider.notifier).setIndex(0);
            ref.invalidate(availableItemsProvider);
            ref.invalidate(dashboardProvider);
            ref.invalidate(reportSnapshotProvider);
            ref.invalidate(creditCustomersProvider);
            
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Sale completed & KRA Outbox updated')),
              );
            }
          },
        );
      },
    );
  }

  Future<CreditCustomerSummary?> _pickCustomer(BuildContext context) async {
    final customers = await ref.read(creditCustomersProvider.future);
    
    return showModalBottomSheet<CreditCustomerSummary>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Choose customer', 
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    // THE ADD CUSTOMER BUTTON FROM PHASE 5
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context); // Close picker
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => const AddCustomerSheet(),
                        );
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('New'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (customers.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20.0),
                    child: Text('No customers found. Add one to give credit.'),
                  )
                else
                  ...customers.map((customer) => ListTile(
                    title: Text(customer.name),
                    subtitle: Text(customer.phone),
                    trailing: Text(AppFormatters.currency(customer.outstanding), 
                      style: const TextStyle(color: AppColors.alertRed)),
                    onTap: () => Navigator.of(context).pop(customer),
                  )),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openBarcodeLookup(BuildContext context, {String title = 'Search items'}) async {
    final items = await ref.read(availableItemsProvider.future);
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
          child: BarcodeLookupSheet(items: items, title: title),
        ),
      ),
    );
    if (selected != null) {
      _handleAddItem(selected);
    }
  }
}

class _QuickPickCard extends StatelessWidget {
  final ShopItem item;
  final VoidCallback onTap;
  const _QuickPickCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bool isOutOfStock = item.quantity <= 0;

    return InkWell(
      onTap: isOutOfStock ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Opacity(
        opacity: isOutOfStock ? 0.5 : 1.0,
        child: Container(
          width: 120,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.cardGrey,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isOutOfStock ? Colors.grey : AppColors.borderGrey),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(item.name, 
                style: TextStyle(
                  fontWeight: FontWeight.w600, 
                  fontSize: 13,
                  decoration: isOutOfStock ? TextDecoration.lineThrough : null,
                ), 
                textAlign: TextAlign.center, 
                maxLines: 2
              ),
              const SizedBox(height: 4),
              if (isOutOfStock)
                const Text('OUT OF STOCK', style: TextStyle(color: AppColors.alertRed, fontSize: 10, fontWeight: FontWeight.bold))
              else
                Text(AppFormatters.currency(item.price), style: const TextStyle(color: AppColors.shopGreen, fontWeight: FontWeight.bold, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutBottomBar extends StatelessWidget {
  final double total;
  final Function(String) onCheckout;
  final bool isEnabled;

  const _CheckoutBottomBar({required this.total, required this.onCheckout, required this.isEnabled});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -5))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total Amount', style: TextStyle(fontSize: 14, color: AppColors.textGrey)),
              Text(AppFormatters.currency(total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.shopGreen)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _PayButton(label: 'CASH', icon: Icons.money, color: AppColors.shopGreen, isEnabled: isEnabled, onTap: () => onCheckout('CASH')),
              const SizedBox(width: 8),
              _PayButton(label: 'MPESA', icon: Icons.phone_android, color: Colors.blue, isEnabled: isEnabled, onTap: () => onCheckout('MPESA')),
              const SizedBox(width: 8),
              _PayButton(label: 'CREDIT', icon: Icons.people, color: AppColors.alertRed, isEnabled: isEnabled, onTap: () => onCheckout('CREDIT')),
            ],
          ),
        ],
      ),
    );
  }
}

class _PayButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool isEnabled;
  final VoidCallback onTap;

  const _PayButton({required this.label, required this.icon, required this.color, required this.isEnabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Opacity(
        opacity: isEnabled ? 1.0 : 0.5,
        child: InkWell(
          onTap: isEnabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Column(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(height: 4),
                Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
