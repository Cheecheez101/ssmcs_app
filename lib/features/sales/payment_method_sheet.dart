import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/shop_repository.dart';
import '../../shared/primary_button.dart';

class PaymentMethodSheet extends StatefulWidget {
  const PaymentMethodSheet({
    super.key,
    required this.items,
    required this.paymentMethod,
    required this.onComplete,
  });

  final List<CartLine> items;
  final String paymentMethod;
  final Future<void> Function() onComplete;

  @override
  State<PaymentMethodSheet> createState() => _PaymentMethodSheetState();
}

class _PaymentMethodSheetState extends State<PaymentMethodSheet> {
  bool _completed = false;
  bool _busy = false;

  double get total => widget.items.fold<double>(0, (sum, line) => sum + line.lineTotal);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: _completed
              ? Column(
                  key: const ValueKey('done'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle, color: AppColors.shopGreen, size: 72),
                    const SizedBox(height: 12),
                    const Text('Sale completed', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Text(AppFormatters.currency(total)),
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: 'Close',
                      icon: Icons.done,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ],
                )
              : Column(
                  key: const ValueKey('summary'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Complete Sale', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 16),
                    _row('Payment method', widget.paymentMethod),
                    const SizedBox(height: 8),
                    _row('Items', widget.items.length.toString()),
                    const SizedBox(height: 8),
                    _row('Total', AppFormatters.currency(total), emphasized: true),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.shopGreen),
                        onPressed: _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                await widget.onComplete();
                                if (!mounted) {
                                  return;
                                }
                                setState(() {
                                  _busy = false;
                                  _completed = true;
                                });
                                await Future<void>.delayed(const Duration(milliseconds: 700));
                                if (mounted) {
                                  Navigator.of(context).pop(true);
                                }
                              },
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                            : const Text('Complete Sale'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool emphasized = false}) {
    return Row(
      children: [
        Expanded(child: Text(label, style: TextStyle(fontWeight: emphasized ? FontWeight.w600 : FontWeight.w400))),
        Text(value, style: TextStyle(fontWeight: emphasized ? FontWeight.w600 : FontWeight.w400)),
      ],
    );
  }
}
