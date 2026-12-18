import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

/// Cup sizes. Each size adds a fixed amount to the base price.
enum DrinkSize { small, medium, large }

extension DrinkSizeInfo on DrinkSize {
  String get label => switch (this) {
        DrinkSize.small => 'S',
        DrinkSize.medium => 'M',
        DrinkSize.large => 'L',
      };

  String get volume => switch (this) {
        DrinkSize.small => '250 ml',
        DrinkSize.medium => '350 ml',
        DrinkSize.large => '450 ml',
      };

  int get extraPrice => switch (this) {
        DrinkSize.small => 0,
        DrinkSize.medium => 300,
        DrinkSize.large => 600,
      };
}

/// One item of the menu (a drink or a dessert).
class Drink extends Equatable {
  final String id;
  final String name;
  final String category;
  final String description;
  final int price; // base price in KZT (size S)
  final double rating;
  final int calories;
  final IconData icon;
  final Color color;
  final List<String> tags;
  final bool hasSizes;
  final String? badge;
  final String? image; // e.g. assets/images/latte.jpg

  const Drink({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.price,
    required this.rating,
    required this.calories,
    required this.icon,
    required this.color,
    this.tags = const [],
    this.hasSizes = true,
    this.badge,
    this.image,
  });

  /// Two drinks are the same menu item when their ids match.
  @override
  List<Object?> get props => [id];

  /// For saving the cart to disk. Icon and color are not stored:
  /// [Drink.fromJson] uses the defaults of the menu.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'description': description,
        'price': price,
        'rating': rating,
        'calories': calories,
        'tags': tags,
        'hasSizes': hasSizes,
        'badge': badge,
        'image': image,
      };

  factory Drink.fromJson(Map<String, dynamic> json) => Drink(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        category: json['category']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        price: (json['price'] as num?)?.round() ?? 0,
        rating: (json['rating'] as num?)?.toDouble() ?? 0,
        calories: (json['calories'] as num?)?.round() ?? 0,
        icon: Icons.local_cafe,
        color: const Color(0xFF6D4C41),
        tags: [
          if (json['tags'] is List)
            for (final t in json['tags'] as List) t.toString(),
        ],
        hasSizes: json['hasSizes'] != false,
        badge: json['badge'] as String?,
        image: json['image'] as String?,
      );

  /// Price for the chosen size (desserts have a single size).
  int priceFor(DrinkSize size) => hasSizes ? price + size.extraPrice : price;
}

/// A line in the cart: one drink in one size with a quantity.
///
/// Immutable (LAB 12): a change creates a new object with [copyWith], so
/// the CartBloc can compare states with Equatable.
class CartItem extends Equatable {
  /// Upper limit for one line: protects the total from absurd values
  /// (a stuck "+" button, a corrupt saved cart).
  static const maxQuantity = 99;

  final Drink drink;
  final DrinkSize size;
  final int quantity;

  const CartItem({required this.drink, required this.size, this.quantity = 1});

  /// Can "+" still be pressed for this line?
  bool get canIncrease => quantity < maxQuantity;

  CartItem copyWith({int? quantity}) =>
      CartItem(drink: drink, size: size, quantity: quantity ?? this.quantity);

  @override
  List<Object?> get props => [drink, size, quantity];

  int get unitPrice => drink.priceFor(size);
  int get total => unitPrice * quantity;

  Map<String, dynamic> toJson() => {
        'drink': drink.toJson(),
        'size': size.name,
        'quantity': quantity,
      };

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
        drink: Drink.fromJson(json['drink'] as Map<String, dynamic>),
        size: DrinkSize.values.firstWhere(
          (s) => s.name == json['size'],
          orElse: () => DrinkSize.small,
        ),
        quantity:
            ((json['quantity'] as num?)?.toInt() ?? 1).clamp(1, maxQuantity),
      );
}

/// 12500 -> "12 500 ₸"
String formatPrice(int value) {
  final spaced = value.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (match) => ' ',
      );
  return '$spaced ₸';
}
