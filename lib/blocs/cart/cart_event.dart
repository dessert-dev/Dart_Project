import 'package:equatable/equatable.dart';

import '../../models/drink.dart';
import '../../models/product.dart';

/// Everything that can happen to the cart. The UI only `add`s events;
/// the CartBloc decides how the state changes.
sealed class CartEvent extends Equatable {
  const CartEvent();

  @override
  List<Object?> get props => [];
}

/// "Add": the same product + size is merged (quantity grows).
class AddProductEvent extends CartEvent {
  final Product product;
  final DrinkSize size;
  final int quantity;

  const AddProductEvent(
    this.product, {
    this.size = DrinkSize.small,
    this.quantity = 1,
  });

  @override
  List<Object?> get props => [product.id, size, quantity];
}

/// Removes EVERY line (all sizes) of one product, e.g. `product_1`.
class RemoveProductEvent extends CartEvent {
  final String productId;

  const RemoveProductEvent(this.productId);

  @override
  List<Object?> get props => [productId];
}

/// "Order again": puts ready-made lines (e.g. from the order history)
/// into the cart, merged with what is already there.
class AddItemsEvent extends CartEvent {
  final List<CartItem> items;

  const AddItemsEvent(this.items);

  @override
  List<Object?> get props => [items];
}

/// "Clear All".
class ClearCartEvent extends CartEvent {
  const ClearCartEvent();
}

/// Removes one line (one product in one size).
class RemoveLineEvent extends CartEvent {
  final CartItem item;

  const RemoveLineEvent(this.item);

  @override
  List<Object?> get props => [item];
}

/// +1 / -1 for one line; the quantity stays within 1..CartItem.maxQuantity.
class ChangeQuantityEvent extends CartEvent {
  final CartItem item;
  final int delta;

  const ChangeQuantityEvent(this.item, this.delta);

  @override
  List<Object?> get props => [item, delta];
}

/// UNDO: puts back a copy of the cart taken before the removal.
class RestoreCartEvent extends CartEvent {
  final List<CartItem> items;

  const RestoreCartEvent(this.items);

  @override
  List<Object?> get props => [items];
}
