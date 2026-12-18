import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/models/drink.dart';
import 'package:coffee_house/models/order.dart';
import 'package:coffee_house/models/product.dart';
import 'package:coffee_house/providers/orders_provider.dart';

import 'test_helpers.dart';

CartItem _line(int id, {int quantity = 1, DrinkSize size = DrinkSize.small}) {
  final drink = Product(
    id: id,
    title: 'Drink $id',
    price: 1000,
    description: '',
    category: 'Coffee',
    imageUrl: '',
    rating: 4.5,
    reviewCount: 1,
    hasSizes: true,
  ).toDrink();
  return CartItem(drink: drink, size: size, quantity: quantity);
}

void main() {
  test('place() saves a frozen copy, newest first', () {
    final orders = OrdersProvider();
    final first = orders.place([_line(1)], now: DateTime(2026, 12, 1, 9))!;
    final second = orders.place(
      [_line(2, quantity: 2, size: DrinkSize.large)],
      now: DateTime(2026, 12, 2, 9),
    )!;

    expect(orders.orders, [second, first]);
    expect(second.total, 2 * (1000 + DrinkSize.large.extraPrice));
    expect(second.count, 2);
    expect(() => second.items.add(_line(3)), throwsUnsupportedError);
  });

  test('an empty cart is not an order', () {
    final orders = OrdersProvider();
    expect(orders.place(const []), isNull);
    expect(orders.isEmpty, isTrue);
  });

  test('two orders in the same microsecond get different ids', () {
    final orders = OrdersProvider();
    final now = DateTime(2026, 12, 1);
    final a = orders.place([_line(1)], now: now)!;
    final b = orders.place([_line(1)], now: now)!;
    expect(a.id, isNot(b.id));
  });

  test('history survives a restart (saved in prefs)', () async {
    final prefs = await mockPrefs();
    OrdersProvider(prefs: prefs)
        .place([_line(1, quantity: 3)], now: DateTime(2026, 12, 5, 14, 5));

    final restored = OrdersProvider(prefs: prefs).orders.single;
    expect(restored.items.single.quantity, 3);
    expect(restored.createdAt, DateTime(2026, 12, 5, 14, 5));
  });

  test('only the latest maxOrders are kept', () {
    final orders = OrdersProvider();
    for (var i = 0; i < OrdersProvider.maxOrders + 5; i++) {
      orders.place([_line(i + 1)]);
    }
    expect(orders.orders.length, OrdersProvider.maxOrders);
  });

  test('clear() empties the history', () async {
    final prefs = await mockPrefs();
    final orders = OrdersProvider(prefs: prefs)..place([_line(1)]);
    orders.clear();
    expect(orders.isEmpty, isTrue);
    expect(OrdersProvider(prefs: prefs).isEmpty, isTrue);
  });

  test('corrupt JSON or broken lines never crash', () async {
    expect(
      OrdersProvider(prefs: await mockPrefs({'order_history': 'oops'})).isEmpty,
      isTrue,
    );
    final prefs = await mockPrefs({
      'order_history': '[{"id": "1", "items": [{"size": "small"}]}, 42]',
    });
    // The only order has no valid line: it is dropped.
    expect(OrdersProvider(prefs: prefs).isEmpty, isTrue);
  });

  test('Order.number is the last 4 digits of the id', () {
    expect(Order(id: '1234567', createdAt: DateTime(2026)).number, '4567');
    expect(Order(id: '12', createdAt: DateTime(2026)).number, '12');
  });
}
