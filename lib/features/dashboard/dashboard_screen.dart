import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/router.dart';
import '../../core/shop_repository.dart';
import '../../data/providers.dart';
import '../../shared/empty_state.dart';
import '../../shared/logout_menu_button.dart';
import '../auth/auth_provider.dart';
import '../dashboard/dashboard_provider.dart';
import '../stock/stock_provider.dart';
import 'low_stock_widget.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(dashboardProvider);
    final pendingCount = ref.watch(pendingSalesCountProvider);
    final syncedCount = ref.watch(syncedSalesCountProvider);
    final deadLetters = ref.watch(deadLetterCountProvider);
    final stockItems = ref.watch(stockItemsProvider);
    final user =
        ref.watch(authControllerProvider.select((state) => state.user));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.shopGreen,
        foregroundColor: Colors.white,
        title: dashboardAsync.when(
          data: (snapshot) => GestureDetector(
            onTap: (user?.isShopAdmin ?? false)
                ? () => _editShopName(context, ref, snapshot.shopName)
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(snapshot.shopName,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w500)),
                    if (user?.isShopAdmin ?? false)
                      const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child:
                            Icon(Icons.edit, size: 14, color: Colors.white70),
                      ),
                  ],
                ),
                Text(AppFormatters.dateLabel(snapshot.today),
                    style:
                        const TextStyle(fontSize: 12, color: Colors.white70)),
              ],
            ),
          ),
          loading: () => const Text('SSMCS',
              style: TextStyle(fontWeight: FontWeight.w500)),
          error: (_, __) => const Text('SSMCS',
              style: TextStyle(fontWeight: FontWeight.w500)),
        ),
        actions: [
          if (user?.isShopAdmin ?? false)
            IconButton(
              icon: const Icon(Icons.people_outline),
              tooltip: 'Manage Staff',
              onPressed: () =>
                  Navigator.of(context).pushNamed(RouteNames.userManagement),
            ),
          _AlertBell(
            hasAlerts: deadLetters.when(
                data: (count) => count > 0,
                loading: () => false,
                error: (_, __) => false),
            onTap: () {
              if (deadLetters.maybeWhen(
                  data: (count) => count > 0, orElse: () => false)) {
                Navigator.of(context).pushNamed(RouteNames.deadLetter);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No unread alerts')));
              }
            },
          ),
          const LogoutMenuButton(),
          const SizedBox(width: 8),
        ],
      ),
      body: dashboardAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline,
          title: 'Dashboard unavailable',
          message: error.toString(),
          actionLabel: 'Try again',
          onAction: () => ref.refresh(dashboardProvider),
        ),
        data: (snapshot) {
          final lowStock = snapshot.lowStockItems;
          final stockPreview = stockItems.when(
            data: (items) => items,
            loading: () => const <ShopItem>[],
            error: (_, __) => const <ShopItem>[],
          );
          final categories = <String>{};
          for (final item in stockPreview) {
            final category = item.category.trim();
            if (category.isNotEmpty) {
              categories.add(category);
            }
          }
          final categoryList = categories.toList()..sort();
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(dashboardProvider);
              ref.invalidate(pendingSalesCountProvider);
              ref.invalidate(syncedSalesCountProvider);
              ref.invalidate(deadLetterCountProvider);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                _RevenueCard(
                  revenueToday: snapshot.revenueToday,
                  deltaPercent: snapshot.deltaPercent,
                  onTap: () =>
                      Navigator.of(context).pushNamed(RouteNames.reports),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'Sales today',
                        value: snapshot.salesToday.toString(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        label: 'Items sold',
                        value: snapshot.itemsSoldToday.toString(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        label: 'Credit outstanding',
                        value:
                            AppFormatters.currency(snapshot.creditOutstanding),
                        valueColor: AppColors.alertRed,
                        onTap: () =>
                            Navigator.of(context).pushNamed(RouteNames.credit),
                      ),
                    ),
                  ],
                ),
                if (lowStock.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text('Low stock',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  LowStockWidget(items: lowStock),
                ],
                const SizedBox(height: 16),
                const Text('Stock items',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                stockItems.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, _) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Unable to load stock items: $error',
                      style: const TextStyle(color: AppColors.alertRed),
                    ),
                  ),
                  data: (items) => items.isEmpty
                      ? const EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'No stock items',
                          message:
                              'Add items from the Stock tab to see them here.',
                        )
                      : SizedBox(
                          height: 104,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: items.take(8).length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              final item = items[index];
                              return Container(
                                width: 150,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border:
                                      Border.all(color: AppColors.borderGrey),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(item.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                      item.category.isEmpty
                                          ? 'Uncategorized'
                                          : item.category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textGrey),
                                    ),
                                    Text(
                                      '${item.quantity} in stock',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: item.quantity < 5
                                            ? AppColors.alertRed
                                            : AppColors.shopGreen,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                ),
                const SizedBox(height: 16),
                const Text('Stock categories',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                categoryList.isEmpty
                    ? const EmptyState(
                        icon: Icons.category_outlined,
                        title: 'No categories yet',
                        message:
                            'Add or restock items to build your stock categories.',
                      )
                    : SizedBox(
                        height: 44,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: categoryList.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final category = categoryList[index];
                            return Chip(
                              label: Text(category),
                              backgroundColor: AppColors.cardGrey,
                            );
                          },
                        ),
                      ),
                const SizedBox(height: 16),
                const Text('Recent sales',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                if (snapshot.recentSales.isEmpty)
                  const EmptyState(
                    icon: Icons.receipt_long,
                    title: 'No sales yet',
                    message: 'Your latest sales will show here.',
                  )
                else
                  ...snapshot.recentSales.take(5).map(
                        (sale) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _RecentSaleTile(
                            sale: sale,
                            onTap: () => _openSaleSheet(context, sale),
                          ),
                        ),
                      ),
                const SizedBox(height: 8),
                _SyncHealthRow(
                  pending: pendingCount.when(
                      data: (value) => value,
                      loading: () => 0,
                      error: (_, __) => 0),
                  synced: syncedCount.when(
                      data: (value) => value,
                      loading: () => 0,
                      error: (_, __) => 0),
                  deadLetters: deadLetters.when(
                      data: (value) => value,
                      loading: () => 0,
                      error: (_, __) => 0),
                  onDeadLettersTap: () =>
                      Navigator.of(context).pushNamed(RouteNames.deadLetter),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _editShopName(
      BuildContext context, WidgetRef ref, String currentName) async {
    final controller = TextEditingController(text: currentName);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Shop Name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Enter shop name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty && newName != currentName) {
      await ref.read(shopRepositoryProvider).updateShopName(newName);
      ref.invalidate(dashboardProvider);
    }
  }

  Future<void> _openSaleSheet(BuildContext context, SaleSummary sale) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sale ${sale.id}',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                _detailRow('Items', sale.itemNames),
                _detailRow('Amount', AppFormatters.currency(sale.amount)),
                _detailRow('Method', sale.paymentMethod.toUpperCase()),
                _detailRow('Time', AppFormatters.timeLabel(sale.createdAt)),
                const SizedBox(height: 16),
                const Text(
                  'Line item breakdown is shown on the server sale detail screen.',
                  style: TextStyle(color: AppColors.textGrey),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 72,
              child: Text(label,
                  style: const TextStyle(color: AppColors.textGrey))),
          Expanded(
              child: Text(value,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class _RevenueCard extends StatelessWidget {
  const _RevenueCard({
    required this.revenueToday,
    required this.deltaPercent,
    required this.onTap,
  });

  final double revenueToday;
  final double deltaPercent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isUp = deltaPercent >= 0;
    final deltaColor = isUp ? const Color(0xFFDCEFD7) : const Color(0xFFFFD9D9);
    final deltaIcon =
        isUp ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded;

    return Material(
      color: AppColors.shopGreen,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text("Today's revenue",
                  style: TextStyle(color: Colors.white, fontSize: 11)),
              const SizedBox(height: 8),
              Text(
                AppFormatters.currency(revenueToday),
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(deltaIcon, size: 16, color: deltaColor),
                  const SizedBox(width: 4),
                  Text(
                    '${deltaPercent.abs().toStringAsFixed(1)}% vs yesterday',
                    style: TextStyle(
                        color: deltaColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.valueColor = Colors.black,
    this.onTap,
  });

  final String label;
  final String value;
  final Color valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tile = Container(
      height: 92,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderGrey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 11, color: AppColors.textGrey)),
          const SizedBox(height: 6),
          Text(value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: valueColor)),
        ],
      ),
    );
    if (onTap == null) {
      return tile;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: tile,
    );
  }
}

class _RecentSaleTile extends StatelessWidget {
  const _RecentSaleTile({
    required this.sale,
    required this.onTap,
  });

  final SaleSummary sale;
  final VoidCallback onTap;

  Color get _badgeColor {
    return switch (sale.paymentMethod.toUpperCase()) {
      'MPESA' => Colors.blue,
      'CREDIT' => Colors.orange,
      _ => AppColors.shopGreen,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sale.itemNames,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(AppFormatters.timeLabel(sale.createdAt),
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textGrey)),
                    const SizedBox(height: 4),
                    _PaymentBadge(
                        label: sale.paymentMethod.toUpperCase(),
                        color: _badgeColor),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(AppFormatters.currency(sale.amount),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  const Icon(Icons.chevron_right, color: AppColors.textGrey),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentBadge extends StatelessWidget {
  const _PaymentBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 10, fontWeight: FontWeight.w600, color: color)),
    );
  }
}

class _SyncHealthRow extends StatelessWidget {
  const _SyncHealthRow({
    required this.pending,
    required this.synced,
    required this.deadLetters,
    required this.onDeadLettersTap,
  });

  final int pending;
  final int synced;
  final int deadLetters;
  final VoidCallback onDeadLettersTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _MiniChip(label: 'Pending $pending', color: Colors.orange),
        _MiniChip(label: 'Synced $synced', color: AppColors.shopGreen),
        if (deadLetters > 0)
          ActionChip(
            label: Text('Dead letters $deadLetters'),
            avatar: const Icon(Icons.warning_amber_rounded,
                size: 18, color: AppColors.alertRed),
            backgroundColor: const Color(0xFFFFEBEE),
            onPressed: onDeadLettersTap,
          ),
      ],
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

class _AlertBell extends StatelessWidget {
  const _AlertBell({required this.hasAlerts, required this.onTap});

  final bool hasAlerts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: onTap,
          icon: const Icon(Icons.notifications_none_rounded),
          tooltip: 'Alerts',
        ),
        if (hasAlerts)
          Positioned(
            right: 14,
            top: 14,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                  color: Colors.red, shape: BoxShape.circle),
            ),
          ),
      ],
    );
  }
}
