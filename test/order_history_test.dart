import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/blocs/cart/cart_bloc.dart';
import 'package:coffee_house/screens/order_history_screen.dart';

import 'test_helpers.dart';

/// One saved order: 2 x Latte (L) + 1 x Cheesecake.
final _savedOrder = jsonEncode([
  {
    'id': '1765540000000123',
    'createdAt': '2026-12-12T14:05:00.000',
    'items': [
      {
        'drink': {'id': 'product_1', 'name': 'Latte', 'price': 1600},
        'size': 'large',
        'quantity': 2,
      },
      {
        'drink': {
          'id': 'product_2',
          'name': 'Cheesecake',
          'price': 1800,
          'hasSizes': false,
        },
        'size': 'small',
        'quantity': 1,
      },
    ],
  },
]);

Future<void> _openHistory(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Profile & Notes'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('ordersTile')),
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.byKey(const ValueKey('ordersTile')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty history', (tester) async {
    await tester.pumpWidget(
      testApp(await mockPrefs(), session: loggedInSession),
    );
    await tester.pumpAndSettle();
    await _openHistory(tester);
    expect(find.byType(OrderHistoryScreen), findsOneWidget);
    expect(find.textContaining('No orders yet'), findsOneWidget);
    expect(find.byTooltip('Clear history'), findsNothing);
  });

  testWidgets('saved order is listed; Order again fills the cart',
      (tester) async {
    final prefs = await mockPrefs({'order_history': _savedOrder});
    await tester.pumpWidget(testApp(prefs, session: loggedInSession));
    await tester.pumpAndSettle();
    await _openHistory(tester);

    expect(find.text('Order #0123'), findsOneWidget);
    expect(find.text('2026-12-12 14:05'), findsOneWidget);
    expect(find.text('2 x Latte (L)'), findsOneWidget);
    expect(find.text('1 x Cheesecake'), findsOneWidget);
    // (1600 + 600) * 2 + 1800 = 6200
    expect(find.text('Total 6 200 ₸'), findsOneWidget);

    await tester.tap(find.text('Order again'));
    await tester.pump();
    final cart =
        tester.element(find.byType(OrderHistoryScreen)).read<CartBloc>().state;
    expect(cart.count, 3);
    expect(cart.totalPrice, 6200);
    expect(find.text('Order #0123 added to cart'), findsOneWidget);
  });

  testWidgets('Clear history asks first, then empties the list',
      (tester) async {
    final prefs = await mockPrefs({'order_history': _savedOrder});
    await tester.pumpWidget(testApp(prefs, session: loggedInSession));
    await tester.pumpAndSettle();
    await _openHistory(tester);

    await tester.tap(find.byTooltip('Clear history'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Order #0123'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear history'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmClearHistory')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No orders yet'), findsOneWidget);
    expect(prefs.getString('order_history'), '[]');
  });
}
