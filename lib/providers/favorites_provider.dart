import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/local_storage.dart';

/// Favorite products of the app (by product id), shared by the list,
/// the grid and the detail screen.
class FavoritesProvider extends ChangeNotifier {
  // NOT final: every change builds a NEW set and assigns it here.
  // Listeners (context.select, Equatable) compare the old and the new
  // reference; a set mutated in place is the same object and looks unchanged.
  Set<int> _ids = {};
  final SharedPreferences? _prefs;

  /// With [prefs] the ids are loaded on creation and saved after every
  /// change (LAB 11). Without it the favorites live in memory only.
  FavoritesProvider({SharedPreferences? prefs}) : _prefs = prefs {
    final saved = _prefs?.getStringList(LocalStorage.favoriteIds);
    if (saved != null) _ids = saved.map(int.tryParse).whereType<int>().toSet();
  }

  /// Read-only view of the favorite ids.
  UnmodifiableSetView<int> get ids => UnmodifiableSetView(_ids);

  bool isFavorite(int id) => _ids.contains(id);

  /// Adds the id, or removes it when it is already a favorite.
  void toggle(int id) {
    _ids = _ids.contains(id)
        ? {
            for (final i in _ids)
              if (i != id) i,
          }
        : {..._ids, id};
    _prefs?.setStringList(
      LocalStorage.favoriteIds,
      _ids.map((i) => '$i').toList(),
    );
    notifyListeners();
  }
}
