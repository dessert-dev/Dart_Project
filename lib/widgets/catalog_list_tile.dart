import 'package:flutter/material.dart';

import '../models/drink.dart';
import '../theme/app_theme.dart';
import 'add_to_cart_button.dart';
import 'drink_banner.dart';

/// One row of the List Feed, laid out like the menus of Dodo / Drinkit:
/// a big rounded photo, the name, a short description, then the price and
/// the round "+" button. Everything shrinks or ellipsizes, so it never
/// overflows (checked by tests at 320 px width with 150% text).
class CatalogListTile extends StatelessWidget {
  final Drink drink;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

  /// How many of this product are in the cart (0 = not in the cart).
  final int cartCount;
  final VoidCallback onToggleCart;
  final String? heroTag; // LAB 10: Hero transition to the detail screen

  const CatalogListTile({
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
    final textTheme = Theme.of(context).textTheme;

    return Material(
      // Opaque, so the swipe backgrounds stay hidden until the row moves.
      color: Theme.of(context).scaffoldBackgroundColor,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  width: 92,
                  height: 92,
                  child: DrinkBanner(
                    drink: drink,
                    iconSize: 32,
                    heroTag: heroTag,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            drink.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        _HeartButton(
                          isFavorite: isFavorite,
                          onPressed: onFavorite,
                        ),
                      ],
                    ),
                    if (drink.badge != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          drink.badge!.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w800,
                            color: scheme.tertiary,
                          ),
                        ),
                      ),
                    Text(
                      drink.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        // Price + rating take the free width, so the "+"
                        // always sits at the right edge.
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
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
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: AppTheme.star,
                              ),
                              Text(
                                ' ${drink.rating}',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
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
      ),
    );
  }
}

/// Small heart next to the name (no circle: the row is not on a photo).
class _HeartButton extends StatelessWidget {
  final bool isFavorite;
  final VoidCallback onPressed;

  const _HeartButton({required this.isFavorite, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isFavorite ? 'Remove from favorites' : 'Add to favorites',
      child: InkResponse(
        onTap: onPressed,
        radius: 20,
        child: Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 4),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, a) =>
                ScaleTransition(scale: a, child: child),
            child: Icon(
              isFavorite ? Icons.favorite : Icons.favorite_border,
              key: ValueKey(isFavorite),
              size: 22,
              color: isFavorite
                  ? const Color(0xFFE91E63)
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
