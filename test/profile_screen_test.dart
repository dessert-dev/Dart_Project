import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:coffee_house/screens/login_screen.dart';
import 'package:coffee_house/screens/product_list_screen.dart';

import 'test_helpers.dart';

/// A logged-in user (saved session) unless [values] say otherwise.
Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) =>
    mockPrefs(values);

/// The whole app with the Profile screen opened through the AppBar icon.
Future<void> _openProfile(
  WidgetTester tester,
  SharedPreferences prefs, {
  Size size = const Size(800, 1200),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: testApp(prefs, session: loggedInSession),
    ),
  );
  await tester.tap(find.byTooltip('Profile & Notes'));
  await tester.pumpAndSettle();
}

Future<void> _addNote(WidgetTester tester, String text) async {
  // the list is lazy: bring the field into view first (small screens)
  await tester.drag(find.byType(ListView), const Offset(0, 5000));
  await tester.pump();
  await tester.scrollUntilVisible(
    find.widgetWithText(TextField, 'New note'),
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.enterText(find.widgetWithText(TextField, 'New note'), text);
  await tester.tap(find.byTooltip('Add note'));
  await tester.pump();
}

void main() {
  testWidgets('dark mode saved in prefs: first frame uses the dark theme',
      (tester) async {
    final prefs = await _prefs({'app_theme_dark_mode': true});
    await tester.pumpWidget(testApp(prefs, session: loggedInSession));
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    final context = tester.element(find.byType(ProductListScreen));
    expect(Theme.of(context).brightness, Brightness.dark);
  });

  testWidgets('light by default', (tester) async {
    await tester.pumpWidget(testApp(await _prefs(), session: loggedInSession));
    final context = tester.element(find.byType(ProductListScreen));
    expect(Theme.of(context).brightness, Brightness.light);
  });

  testWidgets('guest header, then save name shows Hello, Ann', (tester) async {
    final prefs = await _prefs();
    await _openProfile(tester, prefs);
    expect(find.text('Profile & Notes'), findsOneWidget);
    expect(find.text('Hello, Guest User'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Username'), 'Ann');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Hello, Ann'), findsOneWidget);
    expect(find.text('Name saved'), findsOneWidget);
    expect(prefs.getString('user_display_name'), 'Ann');
  });

  testWidgets('saved name is shown and prefilled on launch', (tester) async {
    await _openProfile(tester, await _prefs({'user_display_name': 'Bob'}));
    expect(find.text('Hello, Bob'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Bob'), findsOneWidget);
  });

  testWidgets('notes: add two (newest on top), toggle, delete + UNDO',
      (tester) async {
    final prefs = await _prefs();
    await _openProfile(tester, prefs);
    expect(find.text('No notes yet'), findsOneWidget);

    await _addNote(tester, 'first');
    await _addNote(tester, 'second');
    expect(find.text('No notes yet'), findsNothing);
    expect(find.text('2 notes · 0 done'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('second')).dy,
      lessThan(tester.getTopLeft(find.text('first')).dy),
    );

    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    expect(find.text('2 notes · 1 done'), findsOneWidget);
    final style = tester.widget<Text>(find.text('second')).style!;
    expect(style.decoration, TextDecoration.lineThrough);

    await tester.tap(find.byTooltip('Delete note').first);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
    expect(find.text('Note deleted'), findsOneWidget);
    expect(prefs.getString('notes_list'), isNot(contains('second')));

    await tester.tap(find.text('UNDO'));
    await tester.pump();
    expect(
      tester.getTopLeft(find.text('second')).dy,
      lessThan(tester.getTopLeft(find.text('first')).dy),
    );
    expect(prefs.getString('notes_list'), contains('second'));
  });

  testWidgets('swipe left deletes a note; UNDO puts it back in place',
      (tester) async {
    final prefs = await _prefs();
    await _openProfile(tester, prefs);
    await _addNote(tester, 'first');
    await _addNote(tester, 'second');
    await tester.ensureVisible(find.text('second'));
    await tester.pumpAndSettle();

    // a short drag is not enough: the row springs back
    await tester.drag(find.text('second'), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);

    await tester.drag(find.text('second'), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
    expect(find.text('Note deleted'), findsOneWidget);
    expect(find.text('1 note · 0 done'), findsOneWidget);
    expect(prefs.getString('notes_list'), isNot(contains('second')));

    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(find.text('2 notes · 0 done'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('second')).dy,
      lessThan(tester.getTopLeft(find.text('first')).dy),
    );
    expect(prefs.getString('notes_list'), contains('second'));
  });

  testWidgets('Clear All notes asks first; Cancel keeps them, UNDO returns',
      (tester) async {
    final prefs = await _prefs();
    await _openProfile(tester, prefs);
    expect(find.text('Clear All'), findsNothing); // nothing to clear

    await _addNote(tester, 'first');
    await _addNote(tester, 'second');
    await tester.ensureVisible(find.text('Clear All'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    expect(find.text('Clear all notes?'), findsOneWidget);
    expect(find.text('All 2 notes will be deleted.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('2 notes · 0 done'), findsOneWidget);

    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmClearNotes')));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
    expect(find.text('Notes cleared'), findsOneWidget);
    expect(prefs.getString('notes_list'), isNot(contains('first')));

    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(find.text('2 notes · 0 done'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('second')).dy,
      lessThan(tester.getTopLeft(find.text('first')).dy),
    );
    expect(prefs.getString('notes_list'), contains('first'));
  });

  testWidgets('account section shows the e-mail; Log out returns to login',
      (tester) async {
    final prefs = await _prefs();
    final storage = FakeSessionStorage(loggedInSession);
    await tester.pumpWidget(
      testApp(prefs, session: loggedInSession, storage: storage),
    );
    // Flutter's test binding gives a mobile-sized view: open the profile.
    await tester.tap(find.byTooltip('Profile & Notes'));
    await tester.pumpAndSettle();
    expect(find.text('student@narxoz.kz'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('logoutButton')));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ProductListScreen), findsNothing);
    expect(storage.stored, isNull); // the token is gone from secure storage
    expect(storage.clears, 1);
  });

  testWidgets('empty note is ignored', (tester) async {
    await _openProfile(tester, await _prefs());
    await _addNote(tester, '   ');
    expect(find.text('No notes yet'), findsOneWidget);
  });

  testWidgets('the Dark mode switch flips the Theme brightness',
      (tester) async {
    final prefs = await _prefs();
    await _openProfile(tester, prefs);
    Brightness now() => Theme.of(
          tester.element(find.text('Dark mode')),
        ).brightness;
    expect(now(), Brightness.light);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(now(), Brightness.dark);
    expect(prefs.getBool('app_theme_dark_mode'), isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(now(), Brightness.light);
  });

  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0, 1024.0]) {
      for (final scale in [1.0, 1.5]) {
        final mode = dark ? 'dark' : 'light';
        testWidgets('no overflow: width $width, text x$scale, $mode',
            (tester) async {
          final prefs = await _prefs({
            'app_theme_dark_mode': dark,
            'user_display_name': 'A Very Long Display Name Of The User Here',
          });
          await _openProfile(
            tester,
            prefs,
            size: Size(width, 700),
            textScale: scale,
          );
          for (var i = 1; i <= 4; i++) {
            await _addNote(
              tester,
              'Long note $i: remember to buy a lot of fresh coffee beans, '
              'oat milk, caramel syrup and paper cups for the whole week',
            );
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
