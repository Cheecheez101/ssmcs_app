import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shop_repository.dart';
import '../../data/providers.dart';

final availableItemsProvider = FutureProvider<List<ShopItem>>((ref) async {
  final repo = ref.watch(shopRepositoryProvider);
  return repo.loadItems();
});

class CartController extends Notifier<List<CartLine>> {
  @override
  List<CartLine> build() => const <CartLine>[];

  bool addItem(ShopItem item) {
    if (item.quantity <= 0) return false;

    final index = state.indexWhere((line) => line.item.id == item.id);
    if (index == -1) {
      state = <CartLine>[...state, CartLine(item: item, quantity: 1)];
      return true;
    }

    if (state[index].quantity >= item.quantity) return false;

    final next = [...state];
    next[index] = CartLine(item: next[index].item, quantity: next[index].quantity + 1);
    state = next;
    return true;
  }

  bool increment(String itemId) {
    final index = state.indexWhere((line) => line.item.id == itemId);
    if (index == -1) return false;
    
    final line = state[index];
    if (line.quantity >= line.item.quantity) return false;

    state = [
      for (final l in state)
        if (l.item.id == itemId) CartLine(item: l.item, quantity: l.quantity + 1) else l,
    ];
    return true;
  }

  void decrement(String itemId) {
    final next = <CartLine>[];
    for (final line in state) {
      if (line.item.id != itemId) {
        next.add(line);
        continue;
      }
      if (line.quantity > 1) {
        next.add(CartLine(item: line.item, quantity: line.quantity - 1));
      }
    }
    state = next;
  }

  void remove(String itemId) {
    state = state.where((line) => line.item.id != itemId).toList(growable: false);
  }

  void clear() => state = const <CartLine>[];
}

final cartProvider = NotifierProvider<CartController, List<CartLine>>(CartController.new);
