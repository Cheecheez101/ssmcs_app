import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/shop_repository.dart';
import '../../shared/empty_state.dart';
import '../../shared/stat_card.dart';
import 'reports_provider.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(reportRangeProvider);
    final report = ref.watch(reportSnapshotProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CSV export started')));
            },
            icon: const Icon(Icons.download),
          ),
        ],
      ),
      body: SafeArea(
        child: report.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyState(
            icon: Icons.error_outline,
            title: 'Reports unavailable',
            message: error.toString(),
            actionLabel: 'Retry',
            onAction: () => ref.refresh(reportSnapshotProvider),
          ),
          data: (snapshot) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<ReportRange>(
                  segments: const [
                    ButtonSegment(value: ReportRange.today, label: Text('Today')),
                    ButtonSegment(value: ReportRange.week, label: Text('This Week')),
                    ButtonSegment(value: ReportRange.month, label: Text('This Month')),
                  ],
                  selected: <ReportRange>{range},
                  onSelectionChanged: (values) => ref.read(reportRangeProvider.notifier).setRange(values.first),
                ),
                const SizedBox(height: 16),
                Container(
                  height: 240,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardGrey,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.borderGrey),
                  ),
                  child: snapshot.points.isEmpty
                      ? const EmptyState(
                          icon: Icons.bar_chart,
                          title: 'No sales data',
                          message: 'Choose a different date range.',
                        )
                      : BarChart(
                          BarChartData(
                            alignment: BarChartAlignment.spaceAround,
                            maxY: snapshot.points.map((p) => p.value).fold<double>(0, (a, b) => a > b ? a : b) * 1.2 + 1,
                            barTouchData: BarTouchData(enabled: false),
                            titlesData: FlTitlesData(
                              leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (value, meta) {
                                    final index = value.toInt();
                                    if (index < 0 || index >= snapshot.points.length) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(snapshot.points[index].label, style: const TextStyle(fontSize: 11)),
                                    );
                                  },
                                ),
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            gridData: const FlGridData(show: false),
                            barGroups: [
                              for (var i = 0; i < snapshot.points.length; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: snapshot.points[i].value,
                                      width: 14,
                                      borderRadius: BorderRadius.circular(6),
                                      color: AppColors.shopGreen,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: StatCard(label: 'Total Revenue', value: AppFormatters.currency(snapshot.totalRevenue), color: AppColors.shopGreen)),
                    const SizedBox(width: 8),
                    Expanded(child: StatCard(label: 'Tax Collected', value: AppFormatters.currency(snapshot.totalTaxCollected), color: AppColors.alertRed)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: StatCard(label: 'Sales Count', value: snapshot.totalSalesCount.toString())),
                    const SizedBox(width: 8),
                    Expanded(child: StatCard(label: 'Avg Sale', value: AppFormatters.currency(snapshot.averageSaleValue))),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Top selling items', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                if (snapshot.topSellingItems.isEmpty)
                  const EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: 'No top items yet',
                    message: 'Sales will populate this ranking.',
                  )
                else
                  ...snapshot.topSellingItems.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderGrey),
                        ),
                        child: Row(
                          children: [
                            Expanded(child: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                            Text(item.units.toString(), style: const TextStyle(color: AppColors.shopGreen, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                const Text('Category sales', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                if (snapshot.categoryTotals.isEmpty)
                  const EmptyState(
                    icon: Icons.category_outlined,
                    title: 'No category totals yet',
                    message: 'Category sales will appear here.',
                  )
                else
                  ...snapshot.categoryTotals.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: StatCard(label: entry.label, value: AppFormatters.currency(entry.value)),
                    ),
                  ),
                const SizedBox(height: 16),
                const Text('Brand sales', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                if (snapshot.brandTotals.isEmpty)
                  const EmptyState(
                    icon: Icons.sell_outlined,
                    title: 'No brand totals yet',
                    message: 'Brand-level sales will appear here.',
                  )
                else
                  ...snapshot.brandTotals.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: StatCard(label: entry.label, value: AppFormatters.currency(entry.value)),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
