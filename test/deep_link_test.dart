import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:coffee_house/screens/login_screen.dart';
import 'package:coffee_house/screens/product_detail_screen.dart';
import 'package:coffee_house/screens/product_list_screen.dart';
import 'package:coffee_house/screens/product_link_screen.dart';
import 'package:coffee_house/services/product_service.dart';

import 'test_helpers.dart';

final _menu = jsonEncode([
  {
    'id': 1,
    'title': 'Test Latte',
    'price': 1600,
    'description': 'Milk',
    'category': 'Coffee',
    'image': 'https://example.com/latte.jpg',
    'rating': {'rate': 4.8, 'count': 120},
  },
]);

ProductService _service({int failFirst = 0}) {
  var calls = 0;
  return ProductService(
    client: MockClient((_) async {
      calls++;
      if (calls <= failFirst) throw http.ClientException('offline');
      return http.Response(_menu, 200);
    }),
  );
}

Future<FakeDeepLinkService> _pump(
  WidgetTester tester, {
  bool loggedIn = true,
  ProductService? service,
}) async {
  final links = FakeDeepLinkService();
  await tester.pumpWidget(
    testApp(
      await mockPrefs(),
      session: loggedIn ? loggedInSession : null,
      productService: service ?? _service(),
      deepLinks: links,
      authDelay: Duration.zero,
    ),
  );
  await tester.pumpAndSettle();
  return links;
}

/// Delivers a link and lets the navigation finish.
Future<void> _open(
  WidgetTester tester,
  FakeDeepLinkService links,
  String link,
) async {
  links.emit(link);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('logged in: the link opens the product detail', (tester) async {
    final links = await _pump(tester);
    await _open(tester, links, 'narxoz://store/product/1');

    expect(find.byType(ProductDetailScreen), findsOneWidget);
    expect(find.text('Product details'), findsOneWidget);
    // One AppBar only: no nested duplicate.
    expect(find.byType(AppBar), findsOneWidget);
  });

  testWidgets('Back from the opened product leads to the menu', (tester) async {
    final links = await _pump(tester);
    await _open(tester, links, 'narxoz://store/product/1');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ProductListScreen), findsOneWidget);
    expect(find.byType(ProductLinkScreen), findsNothing);
  });

  testWidgets('logged out: the link waits, opens after login, Back = menu', (
    tester,
  ) async {
    final links = await _pump(tester, loggedIn: false);
    await _open(tester, links, 'narxoz://store/product/1');
    // Still on the login screen: nothing was pushed.
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ProductLinkScreen), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('emailField')),
      'student@narxoz.kz',
    );
    await tester.enterText(
      find.byKey(const ValueKey('passwordField')),
      '123456',
    );
    await tester.tap(find.byKey(const ValueKey('loginButton')));
    await tester.pumpAndSettle();
    expect(find.byType(ProductDetailScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ProductListScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('unknown id: Product not found, button goes to the menu', (
    tester,
  ) async {
    final links = await _pump(tester);
    await _open(tester, links, 'narxoz://store/product/999');
    expect(find.text('Product not found'), findsOneWidget);

    await tester.tap(find.text('Back to menu'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductListScreen), findsOneWidget);
    expect(find.text('Product not found'), findsNothing);
  });

  testWidgets('link screen: error shows Retry, Retry loads the product', (
    tester,
  ) async {
    // 1st call fails; the 2nd waits for the gate, so we can see the spinner.
    final gate = Completer<http.Response>();
    var calls = 0;
    final service = ProductService(
      client: MockClient((_) async {
        calls++;
        if (calls == 1) throw http.ClientException('offline');
        return gate.future;
      }),
    );
    await tester.pumpWidget(
      testApp(
        await mockPrefs(),
        session: loggedInSession,
        productService: _service(),
        deepLinks: FakeDeepLinkService(),
      ),
    );
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => ProductLinkScreen(productId: 1, service: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No internet connection'), findsOneWidget);

    await tester.tap(find.text('Retry Connection'));
    await tester.pump(); // spinner first
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gate.complete(http.Response(_menu, 200));
    await tester.pumpAndSettle();
    expect(find.byType(ProductDetailScreen), findsOneWidget);
    expect(find.text('Test Latte'), findsWidgets);
  });

  testWidgets('invalid links are ignored', (tester) async {
    final links = await _pump(tester);
    await _open(tester, links, 'https://example.com/product/1');
    await _open(tester, links, 'narxoz://store/product/abc');
    await _open(tester, links, 'narxoz://store/product/-1');
    expect(find.byType(ProductListScreen), findsOneWidget);
    expect(find.byType(ProductLinkScreen), findsNothing);
  });
}
