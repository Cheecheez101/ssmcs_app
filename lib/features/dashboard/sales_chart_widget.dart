import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/providers.dart';

class SalesChartWidget extends ConsumerWidget {
  const SalesChartWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingCount = ref.watch(pendingSalesCountProvider);
    final syncedCount = ref.watch(syncedSalesCountProvider);
    final pendingValue = pendingCount.when(
      data: (count) => count,
      loading: () => 0,
      error: (_, __) => 0,
    );
    final syncedValue = syncedCount.when(
      data: (count) => count,
      loading: () => 0,
      error: (_, __) => 0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Sync Health',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _buildStatCard(
              context,
              'Pending',
              pendingCount.when(
                data: (count) => count.toString(),
                loading: () => '...',
                error: (_, __) => '!',
              ),
              Colors.orange,
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              context,
              'Synced',
              syncedCount.when(
                data: (count) => count.toString(),
                loading: () => '...',
                error: (_, __) => '!',
              ),
              Colors.green,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildProgressBar(
          pending: pendingValue,
          synced: syncedValue,
        ),
      ],
    );
  }

  Widget _buildStatCard(BuildContext context, String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[700],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar({required int pending, required int synced}) {
    final total = pending + synced;
    final ratio = total == 0 ? 0.0 : synced / total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            backgroundColor: Colors.orange.withValues(alpha: 0.2),
            valueColor: const AlwaysStoppedAnimation<Color>(Colors.green),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${(ratio * 100).toStringAsFixed(1)}% Synced',
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }
}
