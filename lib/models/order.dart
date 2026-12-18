import 'package:equatable/equatable.dart';

import 'drink.dart';

/// A placed order: a frozen copy of the cart lines at checkout time.
///
/// Prices are stored inside the lines ([CartItem.drink]), so the history
/// shows what the user really paid even if the menu changes later.
class Order extends Equatable {
  final String id;
  final DateTime createdAt;

  /// Unmodifiable: an order never changes after it was placed.
  final List<CartItem> items;

  Order({
    required this.id,
    required this.createdAt,
    List<CartItem> items = const [],
  }) : items = List.unmodifiable(items);

  int get total => items.fold(0, (sum, i) => sum + i.total);

  /// Number of cups / pieces (sum of quantities).
  int get count => items.fold(0, (sum, i) => sum + i.quantity);

  /// Short human-friendly number: the last 4 digits of the id.
  String get number => id.length <= 4 ? id : id.substring(id.length - 4);

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'items': items.map((i) => i.toJson()).toList(),
      };

  /// Null-safe: broken lines are skipped instead of crashing the history.
  factory Order.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <CartItem>[];
    if (rawItems is List) {
      for (final raw in rawItems.whereType<Map<String, dynamic>>()) {
        if (raw['drink'] is! Map<String, dynamic>) continue;
        items.add(CartItem.fromJson(raw));
      }
    }
    return Order(
      id: json['id']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      items: items,
    );
  }

  @override
  List<Object?> get props => [id, createdAt, items];
}
