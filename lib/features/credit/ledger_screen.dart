import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/router.dart';
import '../../shared/empty_state.dart';
import 'add_customer_sheet.dart';
import 'credit_provider.dart';

class LedgerScreen extends ConsumerWidget {
  const LedgerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customersAsync = ref.watch(creditCustomersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Credit Ledger'),
        actions: [
          customersAsync.when(
            data: (list) => Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  'Total: ${AppFormatters.currency(list.fold<double>(0, (sum, item) => sum + item.outstanding))}',
                  style: const TextStyle(color: AppColors.alertRed, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
      body: SafeArea(
        child: customersAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyState(
            icon: Icons.error_outline,
            title: 'Credit ledger unavailable',
            message: error.toString(),
            actionLabel: 'Retry',
            onAction: () => ref.refresh(creditCustomersProvider),
          ),
          data: (customers) {
            if (customers.isEmpty) {
              return const EmptyState(
                icon: Icons.people_outline,
                title: 'No credit customers',
                message: 'Customers who owe you will appear here.',
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: customers.length,
              itemBuilder: (context, index) {
                final customer = customers[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: AppColors.borderGrey),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    title: Text(customer.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(customer.phone, style: const TextStyle(color: AppColors.textGrey)),
                        const SizedBox(height: 4),
                        _StatusBadge(overdue: customer.overdue),
                      ],
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Balance Due', style: TextStyle(fontSize: 12, color: AppColors.textGrey)),
                        Text(
                          AppFormatters.currency(customer.outstanding),
                          style: const TextStyle(
                            color: AppColors.alertRed,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    onTap: () => Navigator.of(context).pushNamed(
                      RouteNames.customerDetail, 
                      arguments: customer.id,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addNewCustomer(context, ref),
        label: const Text('Add Customer'),
        icon: const Icon(Icons.person_add_alt_1),
        backgroundColor: AppColors.shopGreen,
        foregroundColor: Colors.white,
      ),
    );
  }

  void _addNewCustomer(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const AddCustomerSheet(),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final bool overdue;
  const _StatusBadge({required this.overdue});

  @override
  Widget build(BuildContext context) {
    final color = overdue ? AppColors.alertRed : AppColors.shopGreen;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        overdue ? 'OVERDUE' : 'GOOD STANDING',
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
