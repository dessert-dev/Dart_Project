import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/cart/cart_bloc.dart';
import '../blocs/cart/cart_state.dart';
import '../models/drink.dart';

/// Floating "View cart" pill at the bottom of the menu, shown while the cart
/// has something in it (the pattern of Wolt, Glovo, Dodo): the user always
/// sees how much the order costs and is one tap away from checkout.
///
/// Only this bar rebuilds on cart changes (BlocBuilder), not the whole menu.
class CartBar extends StatelessWidget {
  final VoidCallback onTap;

  const CartBar({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CartBloc, CartState>(
      buildWhen: (a, b) => a.count != b.count || a.totalPrice != b.totalPrice,
      builder: (context, cart) {
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, animation) => SizeTransition(
            sizeFactor: animation,
            alignment: Alignment.topCenter,
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: cart.isEmpty
              ? const SizedBox(
                  key: ValueKey('noCartBar'), width: double.infinity)
              : SafeArea(
                  key: const ValueKey('cartBar'),
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: _Pill(cart: cart, onTap: onTap),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _Pill extends StatelessWidget {
  final CartState cart;
  final VoidCallback onTap;

  const _Pill({required this.cart, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final onPrimary = scheme.onPrimary;
    return Material(
      color: scheme.primary,
      elevation: 6,
      shadowColor: scheme.primary.withValues(alpha: 0.4),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
          child: Row(
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 36),
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: onPrimary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  '${cart.count}',
                  style: TextStyle(
                    color: onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'View cart',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: onPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    formatPrice(cart.totalPrice),
                    style: TextStyle(
                      color: onPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
