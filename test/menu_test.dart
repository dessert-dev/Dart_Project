import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:coffee_house/models/drink.dart';
import 'package:coffee_house/blocs/cart/cart_bloc.dart';
import 'package:coffee_house/blocs/cart/cart_event.dart';
import 'package:coffee_house/blocs/cart/cart_state.dart';
import 'package:coffee_house/models/product.dart';
import 'package:coffee_house/providers/favorites_provider.dart';
import 'package:coffee_house/providers/orders_provider.dart';
import 'package:coffee_house/screens/product_list_screen.dart';
import 'package:coffee_house/services/product_service.dart';
import 'package:coffee_house/widgets/catalog_list_tile.dart';

import 'test_helpers.dart';

const _longTitle =
    'Very Long Caramel Macchiato With Vanilla Milk And A Golden Caramel Lattice';

/// A small fixture in the shape of api/menu.json.
final _fixture = [
  {
    'id': 1,
    'title': 'Test Latte',
    'price': 1600,
    'description': 'Double espresso with steamed milk.',
    'category': 'Coffee',
    'image': 'https://example.com/assets/images/latte.jpg',
    'rating': {'rate': 4.8, 'count': 120},
    'calories': 190,
    'tags': ['Hot', 'Milk'],
    'badge': 'Bestseller',
  },
  {
    'id': 2,
    'title': 'Test Cheesecake',
    'price': 1800,
    'description': 'Creamy New York style cheesecake.',
    'category': 'Dessert',
    'image': 'https://example.com/b.png',
    'rating': {'rate': 4.7, 'count': 80},
    'hasSizes': false,
  },
  {
    'id': 3,
    'title': _longTitle,
    'price': 109.95,
    'description': 'Smooth and a little bit indulgent.',
    'category': 'Coffee',
    'image': 'https://example.com/c.png',
    'rating': {'rate': 3, 'count': 400},
  },
];
final _body = jsonEncode(_fixture);

/// Test Latte as a Product (the first row of the menu).
Product get _latteProduct =>
    Product.fromJson(_fixture.first as Map<String, dynamic>);

ProductService _okService({void Function()? onCall}) => ProductService(
      client: MockClient((request) async {
        onCall?.call();
        return http.Response(_body, 200);
      }),
    );

Widget _app(ProductService service, {double textScale = 1.0}) {
  return MultiBlocProvider(
    providers: [BlocProvider(create: (_) => CartBloc())],
    child: MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => FavoritesProvider()),
        ChangeNotifierProvider(create: (_) => OrdersProvider()),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: ProductListScreen(service: service),
      ),
    ),
  );
}

CartBloc _bloc(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first).read<CartBloc>();

CartState _cart(WidgetTester tester) => _bloc(tester).state;

Future<void> _openMenu(WidgetTester tester) async {
  await tester.pumpWidget(_app(_okService()));
  await tester.pumpAndSettle();
}

/// Adds Test Latte (the first row) in size L through the S / M / L sheet.
Future<void> _addLatte(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Add to cart').first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('size_large')));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('confirmSize')));
  await tester.pumpAndSettle();
}

void main() {
  group('one cloud menu', () {
    testWidgets('logged-in app opens the menu screen, no cloud icon', (
      tester,
    ) async {
      final prefs = await mockPrefs();
      await tester.pumpWidget(testApp(prefs, session: loggedInSession));
      expect(find.byType(ProductListScreen), findsOneWidget);
      expect(find.text('Bean & Brew'), findsOneWidget);
      expect(find.byTooltip('Cloud menu'), findsNothing);
      expect(find.byIcon(Icons.cloud_outlined), findsNothing);
    });

    testWidgets('spinner while loading, then the product feed', (tester) async {
      final completer = Completer<http.Response>();
      final service = ProductService(
        client: MockClient((r) => completer.future),
      );

      await tester.pumpWidget(_app(service));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      completer.complete(http.Response(_body, 200));
      await tester.pumpAndSettle();

      expect(find.text('Test Latte'), findsOneWidget);
      expect(find.byType(ListView), findsOneWidget);
      expect(find.byType(Divider), findsWidgets);
    });

    testWidgets('error state shows Retry Connection and recovers', (
      tester,
    ) async {
      var online = false;
      final service = ProductService(
        client: MockClient((request) async {
          if (!online) throw http.ClientException('offline');
          return http.Response(_body, 200);
        }),
      );

      await tester.pumpWidget(_app(service));
      await tester.pumpAndSettle();

      expect(find.text('Retry Connection'), findsOneWidget);
      expect(find.text('No internet connection'), findsOneWidget);

      online = true;
      await tester.tap(find.text('Retry Connection'));
      await tester.pumpAndSettle();

      expect(find.text('Test Latte'), findsOneWidget);
      expect(find.text('Retry Connection'), findsNothing);
    });

    testWidgets('pull to refresh re-fetches and shows "Menu updated"', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(_app(_okService(onCall: () => calls++)));
      await tester.pumpAndSettle();
      expect(calls, 1);

      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.text('Menu updated'), findsOneWidget);
    });

    testWidgets('failed refresh keeps the list and shows a snackbar', (
      tester,
    ) async {
      var online = true;
      final service = ProductService(
        client: MockClient((request) async {
          if (!online) throw http.ClientException('offline');
          return http.Response(_body, 200);
        }),
      );
      await tester.pumpWidget(_app(service));
      await tester.pumpAndSettle();

      online = false;
      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('No internet connection'), findsOneWidget); // snackbar
      expect(find.text('Test Latte'), findsOneWidget); // list stays
      expect(find.text('Retry Connection'), findsNothing);
    });
  });

  group('menu features', () {
    testWidgets('header: the cart icon comes before the profile icon', (
      tester,
    ) async {
      await _openMenu(tester);
      final cart = tester.getCenter(find.byTooltip('Cart'));
      final profile = tester.getCenter(find.byTooltip('Profile & Notes'));
      expect(cart.dx, lessThan(profile.dx));
    });

    testWidgets('toggle switches between list and grid', (tester) async {
      await _openMenu(tester);

      await tester.tap(find.byTooltip('Show grid'));
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsOneWidget);
      expect(find.byType(Divider), findsNothing);

      await tester.tap(find.byTooltip('Show list'));
      await tester.pumpAndSettle();
      expect(find.byType(Divider), findsWidgets);
    });

    testWidgets('search is debounced by 300 ms; clearing is immediate', (
      tester,
    ) async {
      await _openMenu(tester);
      expect(find.text('3 of 3 items'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'cheese');
      await tester.pump(const Duration(milliseconds: 299));
      expect(find.text('3 of 3 items'), findsOneWidget); // not filtered yet

      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('1 of 3 items'), findsOneWidget);
      expect(find.text('Test Latte'), findsNothing);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(find.text('3 of 3 items'), findsOneWidget); // no waiting
    });

    testWidgets('typing again restarts the debounce timer', (tester) async {
      await _openMenu(tester);

      await tester.enterText(find.byType(TextField), 'che');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(find.byType(TextField), 'cheese');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('3 of 3 items'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('1 of 3 items'), findsOneWidget);
    });

    testWidgets('category chips and "Nothing found" with Clear filters', (
      tester,
    ) async {
      await _openMenu(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Dessert'));
      await tester.pump();
      expect(find.text('Test Cheesecake'), findsOneWidget);
      expect(find.text('Test Latte'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Nothing found'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await tester.pump();
      expect(find.text('3 of 3 items'), findsOneWidget);
    });

    testWidgets('sorting by price (low to high)', (tester) async {
      await _openMenu(tester);
      await tester.tap(find.byTooltip('Sort'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Price: low to high'));
      await tester.pumpAndSettle();

      final first = tester.getTopLeft(find.text(_longTitle));
      final latte = tester.getTopLeft(find.text('Test Latte'));
      expect(first.dy < latte.dy, isTrue); // 110 < 1600
    });

    testWidgets('search also matches tags', (tester) async {
      await _openMenu(tester);
      await tester.enterText(find.byType(TextField), 'hot'); // a tag only
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('1 of 3 items'), findsOneWidget);
      expect(find.text('Test Latte'), findsOneWidget);
    });

    testWidgets('sorting by name ignores letter case', (tester) async {
      await _openMenu(tester);
      await tester.tap(find.byTooltip('Sort'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Name A-Z'));
      await tester.pumpAndSettle();

      // "Test Cheesecake" < "Test Latte" < "Very Long ..."
      final cheesecake = tester.getTopLeft(find.text('Test Cheesecake')).dy;
      final latte = tester.getTopLeft(find.text('Test Latte')).dy;
      expect(cheesecake < latte, isTrue);
    });

    testWidgets('All view: swipe left adds to cart and keeps the item', (
      tester,
    ) async {
      await _openMenu(tester);

      // Cheesecake has no sizes: added right away, the row springs back.
      await tester.drag(find.text('Test Cheesecake'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Test Cheesecake'), findsOneWidget);
      expect(find.text('3 of 3 items'), findsOneWidget);
      expect(_cart(tester).count, 1);
      expect(find.text('Test Cheesecake added to cart'), findsOneWidget);

      // A second swipe adds one more (it never removes, unlike the button).
      await tester.drag(find.text('Test Cheesecake'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(_cart(tester).count, 2);
      expect(_cart(tester).items.length, 1);
    });

    testWidgets('All view: swipe left on a drink with sizes opens the sheet', (
      tester,
    ) async {
      await _openMenu(tester);

      await tester.drag(find.text('Test Latte'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirmSize')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirmSize')));
      await tester.pumpAndSettle();
      expect(_cart(tester).count, 1);
      expect(find.text('Test Latte'), findsOneWidget);
    });

    testWidgets('floating cart bar shows the count and opens the cart', (
      tester,
    ) async {
      await _openMenu(tester);
      expect(find.text('View cart'), findsNothing);

      // Cheesecake has no sizes: one tap on its "+" adds it.
      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('Test Cheesecake'),
            matching: find.byType(CatalogListTile),
          ),
          matching: find.byTooltip('Add to cart'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('View cart'), findsOneWidget);

      await tester.tap(find.text('View cart'));
      await tester.pumpAndSettle();
      expect(find.text('Your cart'), findsOneWidget);
      expect(find.text('Total (1)'), findsOneWidget);
    });

    testWidgets('swipe right marks a favorite and keeps the item', (
      tester,
    ) async {
      await _openMenu(tester);

      await tester.drag(find.text('Test Latte'), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Test Latte'), findsOneWidget);
      expect(find.byTooltip('Remove from favorites'), findsOneWidget);

      await tester.tap(find.text('Favorites'));
      await tester.pump();
      expect(find.text('Test Latte'), findsOneWidget);
      expect(find.text('Test Cheesecake'), findsNothing);
    });

    testWidgets('Favorites view: swipe left adds to cart, like the menu', (
      tester,
    ) async {
      await _openMenu(tester);
      await tester.drag(find.text('Test Cheesecake'), const Offset(600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();

      await tester.drag(find.text('Test Cheesecake'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Test Cheesecake'), findsOneWidget); // still a favorite
      expect(find.text('Test Cheesecake added to cart'), findsOneWidget);
      expect(_cart(tester).count, 1);
    });

    testWidgets('Favorites view: swipe right removes; UNDO restores in place', (
      tester,
    ) async {
      await _openMenu(tester);
      for (final title in ['Test Latte', 'Test Cheesecake', _longTitle]) {
        await tester.drag(find.text(title), const Offset(600, 0));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();

      await tester.drag(find.text('Test Cheesecake'), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Test Cheesecake'), findsNothing);
      expect(
        find.text('Test Cheesecake removed from favorites'),
        findsOneWidget,
      );
      expect(find.text('Test Latte'), findsOneWidget);

      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      final y = [
        for (final t in ['Test Latte', 'Test Cheesecake', _longTitle])
          tester.getTopLeft(find.text(t)).dy,
      ];
      expect(y[0] < y[1] && y[1] < y[2], isTrue); // same position
    });

    testWidgets('empty favorites state; "Browse menu" shows the full menu', (
      tester,
    ) async {
      await _openMenu(tester);

      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();
      expect(find.text('No favorites yet'), findsOneWidget);
      expect(find.text('Test Latte'), findsNothing);

      await tester.tap(find.text('Browse menu'));
      await tester.pumpAndSettle();
      expect(find.text('No favorites yet'), findsNothing);
      expect(find.text('Test Latte'), findsOneWidget);
      expect(find.text('3 of 3 items'), findsOneWidget);
    });

    testWidgets('Favorites view: heart tap removes with UNDO', (tester) async {
      await _openMenu(tester);
      await tester.tap(find.byTooltip('Add to favorites').first);
      await tester.pump();
      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();
      expect(find.text('Test Latte'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove from favorites'));
      await tester.pumpAndSettle();
      expect(find.text('No favorites yet'), findsOneWidget);
      expect(find.text('Test Latte removed from favorites'), findsOneWidget);

      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(find.text('Test Latte'), findsOneWidget);
      expect(find.text('No favorites yet'), findsNothing);
    });
  });

  group('cart', () {
    testWidgets('quick add: sizes sheet for drinks, direct for desserts', (
      tester,
    ) async {
      await _openMenu(tester);

      await _addLatte(tester);
      expect(_cart(tester).count, 1);
      expect(_cart(tester).items.first.size.label, 'L');
      expect(_cart(tester).items.first.drink.id, 'product_1');

      // Cheesecake has no sizes: added immediately.
      await tester.tap(find.byTooltip('Add to cart').first);
      await tester.pumpAndSettle();
      expect(_cart(tester).count, 2);
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('2')),
        findsOneWidget,
      );
    });

    testWidgets('cart badge stays in sync between list and cart screen', (
      tester,
    ) async {
      await _openMenu(tester);
      final badge = find.byType(Badge);

      await _addLatte(tester);
      expect(
        find.descendant(of: badge, matching: find.text('1')),
        findsOneWidget,
      );
      expect(find.byTooltip('Remove from cart'), findsOneWidget);

      await tester.tap(find.byTooltip('Cart'));
      await tester.pumpAndSettle();
      expect(find.text('Total (1)'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Your cart is empty'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: badge, matching: find.text('1')),
        findsNothing,
      );
      expect(find.byTooltip('Remove from cart'), findsNothing);
    });

    testWidgets('removing from the row removes ALL sizes; UNDO restores', (
      tester,
    ) async {
      await _openMenu(tester);
      await _addLatte(tester); // Latte L
      _bloc(tester).add(
        AddProductEvent(_latteProduct, quantity: 2),
      ); // Latte S x2
      await tester.pump();
      expect(_cart(tester).count, 3);

      await tester.tap(find.byTooltip('Remove from cart'));
      await tester.pumpAndSettle();
      expect(_cart(tester).items.isEmpty, isTrue);
      expect(find.text('Test Latte removed from cart'), findsOneWidget);

      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(_cart(tester).items.length, 2);
      expect(_cart(tester).items[0].size, DrinkSize.large);
      expect(_cart(tester).items[1].size, DrinkSize.small);
      expect(_cart(tester).count, 3);
    });

    testWidgets('checkout shows the summary and clears the cart', (
      tester,
    ) async {
      await _openMenu(tester);
      await _addLatte(tester);
      await tester.tap(find.byTooltip('Cart'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Checkout'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm your order'), findsOneWidget);

      await tester.tap(find.text('Place order'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Order placed'), findsOneWidget);
      expect(_cart(tester).items.isEmpty, isTrue);

      // The order is in the history; HISTORY opens it.
      final orders = tester
          .element(find.byType(Scaffold).first)
          .read<OrdersProvider>()
          .orders;
      expect(orders.length, 1);
      expect(orders.single.items.single.size, DrinkSize.large);
      await tester.tap(find.text('HISTORY'));
      await tester.pumpAndSettle();
      expect(find.text('Order history'), findsOneWidget);
      expect(find.text('Order again'), findsOneWidget);
    });

    testWidgets('UNDO SnackBar closes by itself after a few seconds', (
      tester,
    ) async {
      await _openMenu(tester);
      await tester.tap(find.byTooltip('Add to cart').at(1)); // cheesecake
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove from cart'));
      await tester.pumpAndSettle();
      expect(find.text('UNDO'), findsOneWidget);

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('UNDO'), findsNothing);
    });

    testWidgets('Clear All asks first; Cancel keeps the cart', (tester) async {
      await _openMenu(tester);
      await _addLatte(tester);
      await tester.tap(find.byTooltip('Cart'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();
      expect(find.text('Clear the cart?'), findsOneWidget);
      expect(
        find.text('The item will be removed from your cart.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Clear the cart?'), findsNothing);
      expect(find.text('Total (1)'), findsOneWidget);
      expect(_cart(tester).count, 1);
    });

    testWidgets('Clear All empties the cart and UNDO brings it back', (
      tester,
    ) async {
      await _openMenu(tester);
      await _addLatte(tester);
      await tester.tap(find.byTooltip('Add to cart').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cart'));
      await tester.pumpAndSettle();
      expect(find.text('Total (2)'), findsOneWidget);

      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();
      expect(find.text('All 2 items will be removed from your cart.'),
          findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirmClearCart')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Your cart is empty'), findsOneWidget);

      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(find.text('Total (2)'), findsOneWidget);
    });
  });

  group('detail', () {
    testWidgets('Hero, carousel views, counter, category and share', (
      tester,
    ) async {
      await _openMenu(tester);
      expect(find.byType(Hero), findsWidgets);

      await tester.tap(find.text('Test Latte'));
      await tester.pumpAndSettle();

      expect(find.text('Product details'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.text('COFFEE'), findsOneWidget);
      expect(find.text('Double espresso with steamed milk.'), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);

      await tester.tap(find.byTooltip('Share'));
      await tester.pumpAndSettle();
      expect(find.text('narxoz://store/product/1'), findsOneWidget);
    });

    testWidgets('favorite is shared with the list; size, qty, add to cart', (
      tester,
    ) async {
      await _openMenu(tester);
      await tester.tap(find.text('Test Latte'));
      await tester.pumpAndSettle();

      expect(find.text('Bestseller'), findsOneWidget);
      expect(find.text('190 kcal'), findsOneWidget);
      expect(find.text('Milk'), findsOneWidget);

      await tester.tap(find.byTooltip('Add to favorites'));
      await tester.pump();
      expect(find.byTooltip('Remove from favorites'), findsOneWidget);

      await tester.ensureVisible(find.text('M'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('M'));
      await tester.pump();
      await tester.ensureVisible(find.byTooltip('Increase quantity'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Increase quantity'));
      await tester.pump();
      expect(find.textContaining('Add to Cart  3 800'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('addToCart')));
      await tester.pump();
      expect(_cart(tester).count, 2);
      expect(_cart(tester).totalPrice, 3800); // (1600 + 300) x 2

      // The SnackBar "CART" action opens the cart screen.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('CART'));
      await tester.pumpAndSettle();
      expect(find.text('Your cart'), findsOneWidget);

      await tester.pageBack();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove from favorites'), findsOneWidget);
    });
  });

  for (final size in const [Size(320, 568), Size(390, 844), Size(1024, 768)]) {
    for (final scale in const [1.0, 1.5]) {
      testWidgets(
          'no overflow at $size, text x$scale (list, grid, empty favorites, detail)',
          (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(_app(_okService(), textScale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Show grid'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Show list'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Favorites'));
        await tester.pumpAndSettle();
        expect(find.text('No favorites yet'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Browse menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Browse menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Test Latte'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('addToCart')).hitTestable(),
          findsOneWidget,
        );
      });
    }
  }
}
