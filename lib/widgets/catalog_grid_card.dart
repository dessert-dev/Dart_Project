import 'package:flutter/material.dart';

import '../models/drink.dart';
import '../theme/app_theme.dart';
import 'add_to_cart_button.dart';
import 'drink_banner.dart';
import 'mini_icon_button.dart';

/// One card of the Grid Catalog (2 columns, childAspectRatio 0.66).
/// The photo is wrapped in Expanded, so the text can never overflow.
class CatalogGridCard extends StatelessWidget {
  final Drink drink;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

  /// How many of this product are in the cart (0 = not in the cart).
  final int cartCount;
  final VoidCallback onToggleCart;
  final String? heroTag; // LAB 10: Hero transition to the detail screen

  const CatalogGridCard({
    super.key,
    required this.drink,
    required this.isFavorite,
    required this.onTap,
    required this.onFavorite,
    required this.cartCount,
    required this.onToggleCart,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: DrinkBanner(
                drink: drink,
                iconSize: 48,
                heroTag: heroTag,
                overlays: [
                  if (drink.badge != null)
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 52,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.tertiary,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              drink.badge!,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: scheme.onTertiary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: MiniIconButton(
                      tooltip: isFavorite
                          ? 'Remove from favorites'
                          : 'Add to favorites',
                      icon: isFavorite ? Icons.favorite : Icons.favorite_border,
                      color: isFavorite ? const Color(0xFFE91E63) : null,
                      onPressed: onFavorite,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    drink.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: AppTheme.star,
                      ),
                      Expanded(
                        child: Text(
                          ' ${drink.rating} · ${drink.category}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            drink.hasSizes
                                ? 'from ${formatPrice(drink.price)}'
                                : formatPrice(drink.price),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      AddToCartButton(
                        count: cartCount,
                        onPressed: onToggleCart,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
