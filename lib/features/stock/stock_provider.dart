import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shop_repository.dart';
import '../../data/providers.dart';

final stockItemsProvider = FutureProvider<List<ShopItem>>((ref) async {
  final repo = ref.watch(shopRepositoryProvider);
  return repo.loadItems();
});
