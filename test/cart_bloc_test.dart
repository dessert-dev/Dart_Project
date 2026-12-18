import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/blocs/cart/cart_bloc.dart';
import 'package:coffee_house/blocs/cart/cart_event.dart';
import 'package:coffee_house/blocs/cart/cart_state.dart';

import 'package:coffee_house/models/drink.dart';
import 'package:coffee_house/models/product.dart';

import 'test_helpers.dart';

Product _product(int id, {double price = 1000, bool hasSizes = true}) =>
    Product(
      id: id,
      title: 'Drink $id',
      price: price,
      description: '',
      category: 'Coffee',
      imageUrl: '',
      rating: 4.5,
      reviewCount: 1,
      hasSizes: hasSizes,
    );

final a = _product(1);
final b = _product(2);
final c = _product(3);

/// Events are handled asynchronously: let the bloc finish its queue.
Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late CartBloc bloc;

  setUp(() => bloc = CartBloc());
  tearDown(() => bloc.close());

  test('starts empty', () {
    expect(bloc.state.items, isEmpty);
    expect(bloc.state.count, 0);
    expect(bloc.state.totalPrice, 0);
  });

  test('AddProductEvent merges the same product + size', () async {
    bloc
      ..add(AddProductEvent(a))
      ..add(AddProductEvent(a, quantity: 2));
    await settle();
    expect(bloc.state.items, hasLength(1));
    expect(bloc.state.count, 3);
    expect(bloc.state.items.first.drink.id, 'product_1');
  });

  test('emits one new state per event', () async {
    final expectation = expectLater(
      bloc.stream.map((s) => s.count),
      emitsInOrder([1, 3]),
    );
    bloc
      ..add(AddProductEvent(a))
      ..add(AddProductEvent(a, quantity: 2));
    await expectation;
  });

  test('different sizes are separate lines', () async {
    bloc
      ..add(AddProductEvent(a))
      ..add(AddProductEvent(a, size: DrinkSize.large));
    await settle();
    expect(bloc.state.items, hasLength(2));
  });

  test('totalPrice and count', () async {
    bloc
      ..add(AddProductEvent(a, quantity: 2)) // 2 x 1000
      ..add(AddProductEvent(b, size: DrinkSize.large)); // 1600
    await settle();
    expect(bloc.state.totalPrice, 3600);
    expect(bloc.state.count, 3);
    expect(bloc.state.contains('product_2'), isTrue);
    expect(bloc.state.contains('product_9'), isFalse);
  });

  test('RemoveProductEvent removes every size of the product', () async {
    bloc
      ..add(AddProductEvent(a))
      ..add(AddProductEvent(b))
      ..add(AddProductEvent(a, size: DrinkSize.large, quantity: 2))
      ..add(const RemoveProductEvent('product_1'));
    await settle();
    expect(bloc.state.items.map((i) => i.drink.id), ['product_2']);
  });

  test('ClearCartEvent empties the cart', () async {
    bloc
      ..add(AddProductEvent(a))
      ..add(AddProductEvent(b))
      ..add(const ClearCartEvent());
    await settle();
    expect(bloc.state.items, isEmpty);
    expect(bloc.state, CartState());
  });

  test('ChangeQuantityEvent never goes below 1', () async {
    bloc.add(AddProductEvent(a));
    await settle();
    final line = bloc.state.items.first;

    bloc.add(ChangeQuantityEvent(line, -1));
    await settle();
    expect(bloc.state.items.first.quantity, 1);

    bloc.add(ChangeQuantityEvent(line, 1));
    await settle();
    expect(bloc.state.items.first.quantity, 2);
  });

  test('RemoveLineEvent removes only that line', () async {
    bloc
      ..add(AddProductEvent(a))
      ..add(AddProductEvent(a, size: DrinkSize.large));
    await settle();
    bloc.add(RemoveLineEvent(bloc.state.items.first));
    await settle();
    expect(bloc.state.items.single.size, DrinkSize.large);
  });

  test('RestoreCartEvent brings back a saved copy (UNDO)', () async {
    bloc
      ..add(AddProductEvent(a))
      ..add(AddProductEvent(b))
      ..add(AddProductEvent(c));
    await settle();
    final backup = bloc.state.items;

    bloc.add(const ClearCartEvent());
    await settle();
    expect(bloc.state.items, isEmpty);

    bloc.add(RestoreCartEvent(backup));
    await settle();
    expect(bloc.state.items, backup);
    expect(bloc.state.count, 3);
  });

  test('state items are unmodifiable', () async {
    bloc.add(AddProductEvent(a));
    await settle();
    expect(() => bloc.state.items.clear(), throwsUnsupportedError);
  });

  group('Equatable', () {
    test('CartStates with equal items are equal', () {
      final item = CartItem(drink: a.toDrink(), size: DrinkSize.small);
      expect(CartState([item]), CartState([item]));
      expect(CartState([item]), isNot(CartState()));
      expect(
        CartState([item]),
        CartState([item.copyWith(quantity: 1)]),
      );
      expect(
        CartState([item]),
        isNot(CartState([item.copyWith(quantity: 2)])),
      );
    });

    test('emitting an equal state again is ignored', () async {
      bloc.add(const ClearCartEvent()); // the very first emit always passes
      await settle();
      var emissions = 0;
      final sub = bloc.stream.listen((_) => emissions++);
      bloc
        ..add(const ClearCartEvent()) // empty -> empty: equal state
        ..add(const RemoveProductEvent('product_9'));
      await settle();
      expect(emissions, 0);
      await sub.cancel();
    });
  });

  group('persistence', () {
    test('cart is restored by a new bloc, and saved after each change',
        () async {
      final prefs = await mockPrefs();
      final first = CartBloc(prefs: prefs)
        ..add(AddProductEvent(a, size: DrinkSize.large, quantity: 2));
      await settle();

      final reborn = CartBloc(prefs: prefs);
      expect(reborn.state.items.single.size, DrinkSize.large);
      expect(reborn.state.count, 2);
      expect(reborn.state.totalPrice, 2 * 1600);

      first.add(const ClearCartEvent());
      await settle();
      expect(CartBloc(prefs: prefs).state.items, isEmpty);
    });

    test('corrupt JSON gives an empty cart', () async {
      final prefs = await mockPrefs({'cart_items': 'oops'});
      expect(CartBloc(prefs: prefs).state.items, isEmpty);
    });
  });

  group('quantity limit', () {
    test('adding is capped at CartItem.maxQuantity', () async {
      bloc.add(AddProductEvent(a, quantity: CartItem.maxQuantity - 1));
      bloc.add(AddProductEvent(a, quantity: 5));
      await settle();
      expect(bloc.state.items.single.quantity, CartItem.maxQuantity);
      expect(bloc.state.items.single.canIncrease, isFalse);
    });

    test('ChangeQuantityEvent never goes above the limit', () async {
      bloc.add(AddProductEvent(a, quantity: CartItem.maxQuantity));
      await settle();
      final line = bloc.state.items.single;
      bloc.add(ChangeQuantityEvent(line, 1));
      await settle();
      expect(bloc.state.items.single.quantity, CartItem.maxQuantity);
    });

    test('a saved quantity above the limit is clamped on load', () async {
      final prefs = await mockPrefs({
        'cart_items': '[{"drink": {"id": "product_1", "name": "X", '
            '"price": 100}, "size": "small", "quantity": 5000}]',
      });
      final restored = CartBloc(prefs: prefs);
      expect(restored.state.items.single.quantity, CartItem.maxQuantity);
      await restored.close();
    });
  });

  group('AddItemsEvent (order again)', () {
    test('merges ready-made lines with the cart', () async {
      bloc.add(AddProductEvent(a, size: DrinkSize.large));
      await settle();
      final drinkA = a.toDrink();
      final drinkB = b.toDrink();
      bloc.add(AddItemsEvent([
        CartItem(drink: drinkA, size: DrinkSize.large, quantity: 2),
        CartItem(drink: drinkB, size: DrinkSize.small),
      ]));
      await settle();
      expect(bloc.state.items.length, 2);
      expect(bloc.state.items[0].quantity, 3); // 1 + 2, same line
      expect(bloc.state.items[1].drink.id, drinkB.id);
      expect(bloc.state.count, 4);
    });

    test('an empty list changes nothing', () async {
      final before = bloc.state;
      bloc.add(const AddItemsEvent([]));
      await settle();
      expect(bloc.state, same(before));
    });
  });
}
