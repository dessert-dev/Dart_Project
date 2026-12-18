import 'package:flutter/material.dart';

import 'swipe_action_background.dart';

/// Pink strip with a heart, revealed while a menu row is swiped
/// left-to-right. In the menu the row springs back (only its favorite flag
/// changes); in the Favorites view it leaves the list, with UNDO.
class SwipeFavoriteBackground extends StatelessWidget {
  final bool isFavorite;
  final BorderRadius? borderRadius;

  const SwipeFavoriteBackground({
    super.key,
    required this.isFavorite,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return SwipeActionBackground(
      icon: isFavorite ? Icons.heart_broken : Icons.favorite,
      label: isFavorite ? 'Unfavorite' : 'Favorite',
      color: const Color(0xFFE91E63),
      startToEnd: true,
      borderRadius: borderRadius,
    );
  }
}

/// Strip revealed while a menu row is swiped right-to-left: quick add to the
/// cart (drinks with sizes open the S / M / L sheet). The row springs back.
class SwipeAddToCartBackground extends StatelessWidget {
  final BorderRadius? borderRadius;

  const SwipeAddToCartBackground({super.key, this.borderRadius});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SwipeActionBackground(
      icon: Icons.add_shopping_cart,
      label: 'Add to cart',
      color: scheme.primary,
      foreground: scheme.onPrimary,
      startToEnd: false,
      borderRadius: borderRadius,
    );
  }
}
