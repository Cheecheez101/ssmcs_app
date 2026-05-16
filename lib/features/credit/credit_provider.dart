import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shop_repository.dart';
import '../../data/providers.dart';

final creditCustomersProvider = FutureProvider<List<CreditCustomerSummary>>((ref) async {
  final repo = ref.watch(shopRepositoryProvider);
  return repo.loadCustomers();
});

final creditCustomerDetailProvider = FutureProvider.family<CreditCustomerDetail, String>((ref, customerId) async {
  final repo = ref.watch(shopRepositoryProvider);
  return repo.loadCustomerDetail(customerId);
});
