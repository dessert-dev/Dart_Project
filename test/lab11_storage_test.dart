import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:coffee_house/models/drink.dart';
import 'package:coffee_house/models/note_item.dart';
import 'package:coffee_house/blocs/cart/cart_bloc.dart';
import 'package:coffee_house/blocs/cart/cart_event.dart';
import 'package:coffee_house/models/product.dart';
import 'package:coffee_house/providers/favorites_provider.dart';
import 'package:coffee_house/providers/notes_provider.dart';
import 'package:coffee_house/providers/settings_provider.dart';

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  group('NoteItem', () {
    test('toJson / fromJson round trip', () {
      const note = NoteItem(
        id: '1',
        title: 'Buy beans',
        dateText: '2026-12-01 14:30',
        isCompleted: true,
      );
      final copy = NoteItem.fromJson(
        jsonDecode(jsonEncode(note.toJson())) as Map<String, dynamic>,
      );
      expect(copy.id, '1');
      expect(copy.title, 'Buy beans');
      expect(copy.dateText, '2026-12-01 14:30');
      expect(copy.isCompleted, isTrue);
    });

    test('fromJson has null-safe fallbacks', () {
      final note = NoteItem.fromJson({'title': null, 'isCompleted': 'yes'});
      expect(note.id, '');
      expect(note.title, '');
      expect(note.dateText, '');
      expect(note.isCompleted, isFalse);
    });
  });

  group('NotesProvider', () {
    test('clear removes all (saved), restoreAll keeps newer notes on top',
        () async {
      final prefs = await _prefs();
      final notes = NotesProvider(prefs);
      expect(notes.clear(), isEmpty); // nothing to clear

      notes.add('first');
      notes.add('second');
      final old = notes.clear();
      expect(notes.notes, isEmpty);
      expect(NotesProvider(prefs).notes, isEmpty); // saved to disk

      notes.add('written later');
      notes.restoreAll(old);
      notes.restoreAll(old); // a second UNDO adds no duplicates
      expect(
        notes.notes.map((n) => n.title),
        ['written later', 'second', 'first'],
      );
      expect(
        NotesProvider(prefs).notes.map((n) => n.title),
        ['written later', 'second', 'first'],
      );
    });

    test('add prepends, toggle, remove, restore are saved to disk', () async {
      final prefs = await _prefs();
      final notes = NotesProvider(prefs);

      notes.add('first');
      notes.add('second');
      notes.add('   '); // ignored
      expect(notes.notes.map((n) => n.title), ['second', 'first']);
      expect(
        notes.notes.first.dateText,
        matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$')),
      );

      notes.toggle(notes.notes.last.id);
      expect(notes.doneCount, 1);

      final removed = notes.remove(notes.notes.first.id)!;
      expect(removed.index, 0);
      expect(notes.notes.map((n) => n.title), ['first']);

      // cold restart: a NEW provider from the same prefs
      var reborn = NotesProvider(prefs);
      expect(reborn.notes.map((n) => n.title), ['first']);
      expect(reborn.notes.first.isCompleted, isTrue);

      notes.restore(removed.note, removed.index);
      reborn = NotesProvider(prefs);
      expect(reborn.notes.map((n) => n.title), ['second', 'first']);
    });

    test('corrupt JSON gives an empty list, no crash', () async {
      final prefs = await _prefs({'notes_list': '{not json'});
      expect(NotesProvider(prefs).notes, isEmpty);
    });
  });

  group('SettingsProvider', () {
    test('falls back to Guest User', () async {
      final settings = SettingsProvider(await _prefs());
      expect(settings.displayName, 'Guest User');
      expect(settings.isDarkMode, isFalse);
    });

    test('save and clear the name', () async {
      final prefs = await _prefs();
      final settings = SettingsProvider(prefs);
      await settings.saveDisplayName('  Ann ');
      expect(settings.displayName, 'Ann');
      expect(prefs.getString('user_display_name'), 'Ann');
      await settings.saveDisplayName('   ');
      expect(settings.displayName, 'Guest User');
      expect(prefs.containsKey('user_display_name'), isFalse);
    });

    test('dark mode persists', () async {
      final prefs = await _prefs();
      await SettingsProvider(prefs).setDarkMode(true);
      expect(prefs.getBool('app_theme_dark_mode'), isTrue);
      expect(SettingsProvider(prefs).isDarkMode, isTrue);
    });
  });

  group('Cart and favorites persistence', () {
    const product = Product(
      id: 1,
      title: 'Latte',
      price: 1600,
      description: 'Milk',
      category: 'Coffee',
      imageUrl: 'https://example.com/latte.jpg',
      rating: 4.8,
      reviewCount: 10,
      calories: 190,
      tags: ['Hot'],
      hasSizes: true,
      badge: 'Bestseller',
    );

    // Events are handled asynchronously: let the bloc finish its queue.
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('cart is restored by a new bloc', () async {
      final prefs = await _prefs();
      final cart = CartBloc(prefs: prefs);
      cart.add(
          const AddProductEvent(product, size: DrinkSize.large, quantity: 2));
      await settle();

      final reborn = CartBloc(prefs: prefs).state;
      expect(reborn.items, hasLength(1));
      final line = reborn.items.first;
      expect(line.drink.id, 'product_1');
      expect(line.drink.tags, ['Hot']);
      expect(line.drink.badge, 'Bestseller');
      expect(line.size, DrinkSize.large);
      expect(line.quantity, 2);
      expect(reborn.totalPrice, 2 * 2200);

      cart.add(const ClearCartEvent());
      await settle();
      expect(CartBloc(prefs: prefs).state.items, isEmpty);
    });

    test('corrupt cart data gives an empty cart', () async {
      final prefs = await _prefs({'cart_items': 'oops'});
      expect(CartBloc(prefs: prefs).state.items, isEmpty);
    });

    test('favorites are restored by a new provider', () async {
      final prefs = await _prefs();
      final favorites = FavoritesProvider(prefs: prefs);
      favorites.toggle(3);
      favorites.toggle(5);
      favorites.toggle(3);
      expect(FavoritesProvider(prefs: prefs).ids, {5});
    });
  });
}
