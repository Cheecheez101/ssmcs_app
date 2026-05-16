import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shop_repository.dart';
import '../../data/providers.dart';

final dashboardProvider = FutureProvider<DashboardSnapshot>((ref) async {
  final repo = ref.watch(shopRepositoryProvider);
  return repo.loadDashboard();
});
