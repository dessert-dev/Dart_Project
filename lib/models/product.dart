import 'package:flutter/material.dart';

import 'drink.dart';

/// One item of the cloud menu (LAB 10), as delivered by the REST API.
/// The JSON shape is the one of https://fakestoreapi.com/products, and
/// `api/menu.json` (the coffee menu of this project) uses the same shape
/// plus the optional coffee fields `calories`, `tags`, `hasSizes`, `badge`.
class Product {
  final int id;
  final String title;
  final double price;
  final String description;
  final String category;
  final String imageUrl;

  /// Optional extra photos (`images` in the JSON); empty when the API has one.
  final List<String> images;
  final double rating;
  final int reviewCount;

  // Optional coffee_house fields (safe defaults when the API has none).
  final int calories;
  final List<String> tags;
  final bool hasSizes;
  final String? badge;

  const Product({
    required this.id,
    required this.title,
    required this.price,
    required this.description,
    required this.category,
    required this.imageUrl,
    this.images = const [],
    required this.rating,
    required this.reviewCount,
    this.calories = 0,
    this.tags = const [],
    this.hasSizes = false,
    this.badge,
  });

  /// Categories of the coffee menu whose items come in S / M / L.
  static const _sizedCategories = {'Coffee', 'Cold', 'Tea'};

  /// JSON numbers arrive as `int` (695) or `double` (109.95).
  /// `as double` would crash on an int, so we read them as `num` and call
  /// `.toDouble()`. Missing or null fields get safe fallbacks.
  factory Product.fromJson(Map<String, dynamic> json) {
    final rawRating = json['rating'];
    final ratingMap = rawRating is Map ? rawRating : const <String, dynamic>{};
    final category = (json['category'] as String?) ?? 'other';
    final rawTags = json['tags'];
    final rawImages = json['images'];

    return Product(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] as String?) ?? 'Untitled',
      // The server may send 1600 (int) or 109.95 (double): read it as num.
      price: (json['price'] as num? ?? 0).toDouble(),
      description: (json['description'] as String?) ?? '',
      category: category,
      imageUrl: (json['image'] as String?) ?? '',
      images:
          rawImages is List ? rawImages.whereType<String>().toList() : const [],
      rating: ((ratingMap['rate'] as num?) ?? 0).toDouble(),
      reviewCount: (ratingMap['count'] as num?)?.toInt() ?? 0,
      calories: (json['calories'] as num?)?.toInt() ?? 0,
      tags: rawTags is List ? rawTags.whereType<String>().toList() : const [],
      hasSizes:
          (json['hasSizes'] as bool?) ?? _sizedCategories.contains(category),
      badge: json['badge'] as String?,
    );
  }

  /// True when the API sends its own list of photos.
  bool get hasOwnGallery => images.isNotEmpty;

  /// Photos for the carousel. With one photo only, the carousel shows it
  /// three times in different views (whole, full-bleed, close-up).
  List<String> get galleryImages =>
      hasOwnGallery ? images : [imageUrl, imageUrl, imageUrl];

  String get deepLink => 'narxoz://store/product/$id';

  /// Adapter for the coffee_house widgets and the global cart (LW8 / LW9),
  /// which work with [Drink]. The id gets a prefix so cart lines
  /// are easy to recognise.
  Drink toDrink() => Drink(
        id: 'product_$id',
        name: title,
        category: category,
        description: description,
        price: price.round(),
        rating: rating,
        calories: calories,
        icon: Icons.local_cafe,
        color: const Color(0xFF6D4C41),
        tags: tags,
        hasSizes: hasSizes,
        badge: badge,
        image: imageUrl.isEmpty ? null : imageUrl,
      );
}
