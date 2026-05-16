import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shop_repository.dart';
import '../../data/providers.dart';

class ReportRangeController extends Notifier<ReportRange> {
  @override
  ReportRange build() => ReportRange.today;

  void setRange(ReportRange range) => state = range;
}

final reportRangeProvider = NotifierProvider<ReportRangeController, ReportRange>(ReportRangeController.new);

final reportSnapshotProvider = FutureProvider<ReportSnapshot>((ref) async {
  final repo = ref.watch(shopRepositoryProvider);
  final range = ref.watch(reportRangeProvider);
  return repo.loadReports(range);
});
