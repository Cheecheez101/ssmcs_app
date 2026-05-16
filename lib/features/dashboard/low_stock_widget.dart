import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/router.dart';
import '../../core/shop_repository.dart';

class LowStockWidget extends StatelessWidget {
  const LowStockWidget({
    super.key,
    required this.items,
  });

  final List<LowStockItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = items[index];
          return ActionChip(
            backgroundColor: Colors.white,
            label: Text('${item.name} • ${item.quantity}', style: const TextStyle(color: AppColors.alertRed)),
            onPressed: () => Navigator.of(context).pushNamed(RouteNames.stockItem, arguments: item.name),
          );
        },
      ),
    );
  }
}
