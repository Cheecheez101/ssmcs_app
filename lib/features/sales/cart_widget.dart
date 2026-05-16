import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/shop_repository.dart';

class CartWidget extends StatelessWidget {
  const CartWidget({
    super.key,
    required this.lines,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
  });

  final List<CartLine> lines;
  final void Function(String itemId) onIncrement;
  final void Function(String itemId) onDecrement;
  final void Function(String itemId) onRemove;

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('Cart is empty'),
        ),
      );
    }
    return ListView.separated(
      itemCount: lines.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final line = lines[index];
        return Dismissible(
          key: ValueKey(line.item.id),
          direction: DismissDirection.endToStart,
          onDismissed: (_) => onRemove(line.item.id),
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: AppColors.alertRed, borderRadius: BorderRadius.circular(16)),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          child: Container(
            padding: const EdgeInsets.all(12),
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
                      Text(line.item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(AppFormatters.currency(line.item.price), style: const TextStyle(color: AppColors.textGrey)),
                    ],
                  ),
                ),
                _Stepper(
                  quantity: line.quantity,
                  onPlus: () => onIncrement(line.item.id),
                  onMinus: () => onDecrement(line.item.id),
                ),
                const SizedBox(width: 12),
                Text(AppFormatters.currency(line.lineTotal), style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.quantity,
    required this.onPlus,
    required this.onMinus,
  });

  final int quantity;
  final VoidCallback onPlus;
  final VoidCallback onMinus;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.borderGrey),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(onPressed: onMinus, icon: const Icon(Icons.remove), constraints: const BoxConstraints(minWidth: 48, minHeight: 48)),
          Text(quantity.toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
          IconButton(onPressed: onPlus, icon: const Icon(Icons.add), constraints: const BoxConstraints(minWidth: 48, minHeight: 48)),
        ],
      ),
    );
  }
}
