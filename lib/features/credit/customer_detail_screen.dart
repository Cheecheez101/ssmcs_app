import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../data/providers.dart';
import '../../shared/empty_state.dart';
import '../../shared/primary_button.dart';
import 'credit_provider.dart';

class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(creditCustomerDetailProvider(customerId));
    return Scaffold(
      appBar: AppBar(title: const Text('Customer Detail')),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline,
          title: 'Customer unavailable',
          message: error.toString(),
          actionLabel: 'Retry',
          onAction: () => ref.refresh(creditCustomerDetailProvider(customerId)),
        ),
        data: (customer) {
          return SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.cardGrey,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.borderGrey),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(customer.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                            ),
                            _Badge(text: customer.overdue ? 'OVERDUE' : 'CURRENT', color: customer.overdue ? AppColors.alertRed : AppColors.shopGreen),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(customer.phone, style: const TextStyle(color: AppColors.textGrey)),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(child: _Metric(label: 'Credit limit', value: AppFormatters.currency(customer.limit))),
                            Expanded(child: _Metric(label: 'Amount used', value: AppFormatters.currency(customer.used))),
                            Expanded(child: _Metric(label: 'Remaining', value: AppFormatters.currency(customer.remaining))),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: customer.progress,
                            minHeight: 10,
                            backgroundColor: Colors.white,
                            color: customer.overdue ? AppColors.alertRed : AppColors.shopGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Transaction history', style: Theme.of(context).textTheme.titleMedium),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: customer.transactions.isEmpty
                      ? const EmptyState(
                          icon: Icons.receipt_long,
                          title: 'No credit history',
                          message: 'This customer has no recorded credit transactions.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: customer.transactions.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final tx = customer.transactions[index];
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.borderGrey),
                              ),
                              child: Row(
                                children: [
                                  Icon(tx.kind == 'payment' ? Icons.payments : Icons.shopping_cart, color: AppColors.shopGreen),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(tx.kind == 'payment' ? 'Payment' : 'Credit sale', style: const TextStyle(fontWeight: FontWeight.w600)),
                                        Text(AppFormatters.dateLabel(tx.date), style: const TextStyle(color: AppColors.textGrey)),
                                      ],
                                    ),
                                  ),
                                  Text(AppFormatters.currency(tx.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.shopGreen),
                      onPressed: () => _recordPayment(context, ref, customerId),
                      child: const Text('Record Payment'),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _recordPayment(BuildContext context, WidgetRef ref, String customerId) async {
    final amountController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 16,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Record Payment', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Amount'),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(AppFormatters.dateLabel(selectedDate)),
                      subtitle: const Text('Payment date'),
                      trailing: const Icon(Icons.calendar_month),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: sheetContext,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (picked != null) {
                          setSheetState(() => selectedDate = picked);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: PrimaryButton(
                        label: 'Confirm',
                        icon: Icons.check,
                        onPressed: () async {
                          final amount = double.tryParse(amountController.text);
                          if (amount == null || amount <= 0) {
                            return;
                          }
                          await ref.read(shopRepositoryProvider).recordCreditPayment(
                                customerId: customerId,
                                amount: amount,
                                date: selectedDate,
                              );
                          ref.invalidate(creditCustomersProvider);
                          ref.invalidate(creditCustomerDetailProvider(customerId));
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payment recorded')));
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textGrey, fontSize: 12)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}
