import 'package:flutter/material.dart';

/// The round "+" button of a menu card (like in Wolt / Dodo / Drinkit).
///
/// Not in the cart: a filled "+" (adds; drinks with sizes open the S / M / L
/// sheet first). In the cart: a tonal pill with a check mark and how many are
/// in the cart; tapping it removes the product from the cart (with UNDO).
class AddToCartButton extends StatelessWidget {
  /// How many of this product are in the cart (all sizes); 0 = not in cart.
  final int count;
  final VoidCallback onPressed;

  const AddToCartButton({
    super.key,
    required this.count,
    required this.onPressed,
  });

  bool get inCart => count > 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: inCart ? 'Remove from cart' : 'Add to cart',
      child: Material(
        color: inCart ? scheme.secondaryContainer : scheme.primary,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: SizedBox(
              height: 36,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: inCart ? 10 : 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      inCart ? Icons.check_rounded : Icons.add_rounded,
                      size: 22,
                      color: inCart
                          ? scheme.onSecondaryContainer
                          : scheme.onPrimary,
                    ),
                    if (inCart) ...[
                      const SizedBox(width: 4),
                      Text(
                        '$count',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
