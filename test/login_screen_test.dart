import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:coffee_house/services/session_storage.dart';
import 'package:coffee_house/screens/login_screen.dart';
import 'package:coffee_house/screens/product_list_screen.dart';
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

ProductService _service() => ProductService(
      client: MockClient((_) async => http.Response(_menu, 200)),
    );

Future<void> _pumpApp(
  WidgetTester tester,
  SharedPreferences prefs, {
  Duration authDelay = const Duration(milliseconds: 1500),
  Session? session,
  FakeSessionStorage? storage,
}) =>
    tester.pumpWidget(
      testApp(
        prefs,
        session: session,
        storage: storage,
        productService: _service(),
        authDelay: authDelay,
      ),
    );

Future<void> _fill(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byKey(const ValueKey('emailField')), email);
  await tester.enterText(find.byKey(const ValueKey('passwordField')), password);
}

void main() {
  testWidgets('logged out: the app starts on the login screen', (tester) async {
    await _pumpApp(tester, await mockPrefs());
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ProductListScreen), findsNothing);
    expect(find.text('Demo: student@narxoz.kz / 123456'), findsOneWidget);
    expect(find.byKey(const ValueKey('loginButton')), findsOneWidget);
  });

  testWidgets('saved session skips the login screen', (tester) async {
    await _pumpApp(tester, await mockPrefs(), session: loggedInSession);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(ProductListScreen), findsOneWidget);
  });

  for (final bad in ['a.b@c', '@narxoz.kz', 'stu dent@narxoz.kz']) {
    testWidgets('e-mail "$bad" is rejected by the form', (tester) async {
      await _pumpApp(tester, await mockPrefs());
      await _fill(tester, bad, '123456');
      await tester.tap(find.byKey(const ValueKey('loginButton')));
      await tester.pump();
      expect(find.text('Enter a valid email'), findsOneWidget);
    });
  }

  testWidgets('form validation: bad e-mail and short password', (tester) async {
    await _pumpApp(tester, await mockPrefs());
    await _fill(tester, 'nope', '123');
    await tester.tap(find.byKey(const ValueKey('loginButton')));
    await tester.pump();
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('At least 6 characters'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('password field can be shown and hidden', (tester) async {
    await _pumpApp(tester, await mockPrefs());
    bool obscured() => tester
        .widget<TextField>(
          find.descendant(
            of: find.byKey(const ValueKey('passwordField')),
            matching: find.byType(TextField),
          ),
        )
        .obscureText;
    expect(obscured(), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(obscured(), isFalse);
  });

  testWidgets('loading: spinner replaces the button', (tester) async {
    await _pumpApp(tester, await mockPrefs());
    await _fill(tester, 'student@narxoz.kz', '123456');
    await tester.tap(find.byKey(const ValueKey('loginButton')));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(const ValueKey('loginButton')), findsNothing);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
  });

  testWidgets('wrong password: red floating SnackBar, stays on login', (
    tester,
  ) async {
    await _pumpApp(tester, await mockPrefs());
    await _fill(tester, 'student@narxoz.kz', 'wrong123');
    await tester.tap(find.byKey(const ValueKey('loginButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump();

    expect(find.text('Wrong email or password'), findsOneWidget);
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    final scheme =
        Theme.of(tester.element(find.byType(LoginScreen))).colorScheme;
    expect(bar.backgroundColor, scheme.error);
    expect(bar.behavior, SnackBarBehavior.floating);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('loginButton')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('correct credentials: menu screen opens', (tester) async {
    final prefs = await mockPrefs();
    final storage = FakeSessionStorage();
    await _pumpApp(tester, prefs, storage: storage);
    await _fill(tester, 'student@narxoz.kz', '123456');
    await tester.tap(find.byKey(const ValueKey('loginButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();

    expect(find.byType(ProductListScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Test Latte'), findsOneWidget);
    // The session token went to the (fake) secure storage, not to prefs.
    expect(storage.stored?.email, 'student@narxoz.kz');
    expect(storage.stored?.token, isNotEmpty);
    expect(prefs.getKeys().contains('auth_email'), isFalse);
  });

  group('cart badge (BlocBuilder)', () {
    testWidgets('stays in sync between menu and cart screen; Clear All + UNDO',
        (tester) async {
      await _pumpApp(tester, await mockPrefs(),
          session: loggedInSession, authDelay: Duration.zero);
      await tester.pumpAndSettle();
      final badge = find.byType(Badge);
      Finder count(String n) =>
          find.descendant(of: badge, matching: find.text(n));

      // Test Latte has sizes: the S / M / L sheet opens first.
      await tester.tap(find.byTooltip('Add to cart').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmSize')));
      await tester.pumpAndSettle();
      expect(count('1'), findsOneWidget);

      await tester.tap(find.byTooltip('Cart'));
      await tester.pumpAndSettle();
      expect(find.text('Total (1)'), findsOneWidget);

      await tester.tap(find.byTooltip('Increase quantity'));
      await tester.pumpAndSettle();
      expect(find.text('Total (2)'), findsOneWidget);

      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmClearCart')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Your cart is empty'), findsOneWidget);
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(find.text('Total (2)'), findsOneWidget);

      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmClearCart')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(count('2'), findsNothing);
      expect(
        tester.widget<Badge>(badge).isLabelVisible,
        isFalse,
      );
    });
  });

  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0, 1024.0]) {
      for (final scale in [1.0, 1.5]) {
        final mode = dark ? 'dark' : 'light';
        testWidgets('login: no overflow, width $width, text x$scale, $mode', (
          tester,
        ) async {
          final size = Size(width, 600);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final prefs = await mockPrefs({'app_theme_dark_mode': dark});
          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: testApp(prefs, productService: _service()),
            ),
          );
          expect(find.byType(LoginScreen), findsOneWidget);
          expect(tester.takeException(), isNull);

          // validation errors make the form taller: still no overflow
          await tester.ensureVisible(find.byKey(const ValueKey('loginButton')));
          await tester.tap(find.byKey(const ValueKey('loginButton')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
