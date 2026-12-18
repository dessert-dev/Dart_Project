import 'package:equatable/equatable.dart';

import '../../models/drink.dart';

/// Immutable snapshot of the cart. A new object is emitted for every change.
class CartState extends Equatable {
  /// Unmodifiable: nobody can change the cart without an event.
  final List<CartItem> items;

  /// Total price of all lines.
  final int totalPrice;

  /// Sum of quantities: the number in the AppBar badge.
  final int count;

  const CartState._(this.items, this.totalPrice, this.count);

  factory CartState([List<CartItem> items = const []]) {
    final list = List<CartItem>.unmodifiable(items);
    return CartState._(
      list,
      list.fold(0, (sum, i) => sum + i.total),
      list.fold(0, (sum, i) => sum + i.quantity),
    );
  }

  bool get isEmpty => items.isEmpty;

  /// Is at least one line of this drink (`product_<id>`) in the cart?
  bool contains(String drinkId) => items.any((i) => i.drink.id == drinkId);

  /// How many of this drink are in the cart, all sizes together (0 = none).
  /// Shown on the "+" button of the menu card.
  int countOf(String drinkId) => items
      .where((i) => i.drink.id == drinkId)
      .fold(0, (sum, i) => sum + i.quantity);

  @override
  List<Object?> get props => [items];
}
