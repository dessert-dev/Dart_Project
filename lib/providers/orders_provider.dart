import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/drink.dart';
import '../models/order.dart';
import '../services/local_storage.dart';

/// A removed order with its old index (for UNDO).
class RemovedOrder {
  final Order order;
  final int index;

  const RemovedOrder(this.order, this.index);
}

/// The order history: every checkout is saved here (newest first).
///
/// Same approach as NotesProvider / JournalProvider: a NEW list on every
/// change, saved as a JSON string. Without [prefs] it lives in memory only
/// (handy for widget tests).
class OrdersProvider extends ChangeNotifier {
  /// Only the latest orders are kept, so the saved JSON cannot grow forever.
  static const maxOrders = 50;

  final SharedPreferences? _prefs;
  List<Order> _orders = [];

  OrdersProvider({SharedPreferences? prefs}) : _prefs = prefs {
    _load();
  }

  UnmodifiableListView<Order> get orders => UnmodifiableListView(_orders);

  bool get isEmpty => _orders.isEmpty;

  void _load() {
    final raw = _prefs?.getString(LocalStorage.orders);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _orders = [
          ...decoded
              .whereType<Map<String, dynamic>>()
              .map(Order.fromJson)
              .where((o) => o.items.isNotEmpty),
        ];
      }
    } catch (_) {
      _orders = []; // corrupt JSON: start with an empty history, no crash
    }
  }

  Future<void> _save() async {
    await _prefs?.setString(
      LocalStorage.orders,
      jsonEncode(_orders.map((o) => o.toJson()).toList()),
    );
  }

  /// Saves the cart [items] as a new order and returns it.
  /// An empty cart is not an order: returns null and saves nothing.
  Order? place(List<CartItem> items, {DateTime? now}) {
    if (items.isEmpty) return null;
    final time = now ?? DateTime.now();
    var id = time.microsecondsSinceEpoch;
    while (_orders.any((o) => o.id == '$id')) {
      id++;
    }
    final order = Order(id: '$id', createdAt: time, items: items);
    _orders = [order, ..._orders.take(maxOrders - 1)];
    notifyListeners();
    _save();
    return order;
  }

  /// Removes one order and saves. Returns it for UNDO (or null).
  RemovedOrder? remove(String id) {
    final i = _orders.indexWhere((o) => o.id == id);
    if (i == -1) return null;
    final removed = RemovedOrder(_orders[i], i);
    _orders = [
      for (final o in _orders)
        if (o.id != id) o,
    ];
    notifyListeners();
    _save();
    return removed;
  }

  /// UNDO for [remove]: puts the order back at its old index.
  void restore(Order order, int index) {
    if (_orders.any((o) => o.id == order.id)) return;
    final at = index > _orders.length ? _orders.length : index;
    _orders = [..._orders.take(at), order, ..._orders.skip(at)];
    notifyListeners();
    _save();
  }

  /// Deletes the whole history and returns it for UNDO.
  List<Order> clear() {
    final old = _orders;
    if (old.isEmpty) return const [];
    _orders = [];
    notifyListeners();
    _save();
    return old;
  }

  /// UNDO for [clear]: the old orders come back after any order placed in
  /// the meantime (newest first stays true), without duplicates.
  void restoreAll(List<Order> old) {
    final ids = {for (final o in _orders) o.id};
    final missing = [
      for (final o in old)
        if (!ids.contains(o.id)) o,
    ];
    if (missing.isEmpty) return;
    _orders = [..._orders, ...missing].take(maxOrders).toList();
    notifyListeners();
    _save();
  }
}
