import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import '../blocs/cart/cart_bloc.dart';
import '../blocs/cart/cart_event.dart';
import '../models/drink.dart';
import '../providers/orders_provider.dart';
import '../utils/snackbar.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/drink_banner.dart';
import '../widgets/quantity_stepper.dart';
import '../widgets/swipe_delete_background.dart';
import 'order_history_screen.dart';

/// Screen 2 of Lab 9: the global cart, laid out like the baskets of Wolt /
/// Dodo: pickup info, one grouped card with the lines (photo, size, stepper),
/// a price summary and a sticky Checkout bar.
///
/// It has no constructor parameters: all data comes from [CartBloc].
/// Everything done here (remove, clear, quantity) is instantly visible on the
/// catalog screen too, because both listen to the same bloc.
class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  /// Removes one line and offers UNDO (restores it at the same position).
  void _removeLine(BuildContext context, CartItem item) {
    final bloc = context.read<CartBloc>();
    final backup = bloc.state.items; // copy before the removal, for UNDO
    if (!backup.contains(item)) return;
    bloc.add(RemoveLineEvent(item));
    showSnack(
      context,
      '${item.drink.name} removed',
      actionLabel: 'UNDO',
      onAction: () => bloc.add(RestoreCartEvent(backup)),
    );
  }

  /// Asks first ("Clear the cart?"); after Clear there is still UNDO.
  Future<void> _clearAll(BuildContext context) async {
    final bloc = context.read<CartBloc>();
    final count = bloc.state.count;
    final ok = await showConfirmDialog(
      context,
      title: 'Clear the cart?',
      message: count == 1
          ? 'The item will be removed from your cart.'
          : 'All $count items will be removed from your cart.',
      confirmLabel: 'Clear',
      icon: Icons.remove_shopping_cart_outlined,
      confirmKey: const ValueKey('confirmClearCart'),
    );
    if (!ok || !context.mounted) return;
    final backup = bloc.state.items;
    bloc.add(const ClearCartEvent());
    showSnack(
      context,
      'Cart cleared',
      actionLabel: 'UNDO',
      onAction: () => bloc.add(RestoreCartEvent(backup)),
    );
  }

  Future<void> _checkout(BuildContext context) async {
    // Everything that needs this context is read BEFORE the await: after
    // the order the cart screen is closed and its context is gone.
    final bloc = context.read<CartBloc>();
    final orders = context.read<OrdersProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _OrderSheet(
        items: bloc.state.items,
        total: bloc.state.totalPrice,
      ),
    );
    if (confirmed != true) return;
    // Saved in the history first, then the cart is emptied.
    final order = orders.place(bloc.state.items);
    if (order == null) return; // the cart was empty: nothing to order
    bloc.add(const ClearCartEvent());
    navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Order placed! Ready in about 10 minutes.'),
          action: SnackBarAction(
            label: 'HISTORY',
            onPressed: () => navigator.push(
              MaterialPageRoute<void>(
                builder: (_) => const OrderHistoryScreen(),
              ),
            ),
          ),
          persist: false, // see showSnack: an action would keep it forever
          duration: const Duration(seconds: 5),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    // watch = this screen rebuilds on every cart change.
    final cart = context.watch<CartBloc>().state;
    final items = cart.items;

    return Scaffold(
      appBar: AppBar(title: const Text('Your cart')),
      body: SafeArea(
        child: items.isEmpty
            ? const _EmptyCart()
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      const _PickupCard(),
                      const SizedBox(height: 20),
                      // "3 items ............ [Clear All]"
                      Row(
                        children: [
                          Expanded(
                            child: _SectionTitle(
                              '${cart.count} '
                              '${cart.count == 1 ? 'item' : 'items'}',
                            ),
                          ),
                          _ClearAllButton(onPressed: () => _clearAll(context)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var i = 0; i < items.length; i++) ...[
                              if (i > 0) const Divider(indent: 100),
                              _dismissibleLine(context, items[i]),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      _Summary(cart.totalPrice),
                      const SizedBox(height: 12),
                      Text(
                        'Swipe a line to the left to delete it.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
      bottomNavigationBar: items.isEmpty
          ? null
          : _CheckoutBar(
              count: cart.count,
              total: cart.totalPrice,
              onCheckout: () => _checkout(context),
            ),
    );
  }

  Widget _dismissibleLine(BuildContext context, CartItem item) {
    final bloc = context.read<CartBloc>();
    return Dismissible(
      key: ValueKey('${item.drink.id}_${item.size.name}'),
      direction: DismissDirection.endToStart,
      background: const SwipeDeleteBackground(),
      onDismissed: (_) => _removeLine(context, item),
      child: _CartLine(
        item: item,
        onMinus: () => bloc.add(ChangeQuantityEvent(item, -1)),
        // Disabled at the limit, so the user sees why nothing happens.
        onPlus: item.canIncrease
            ? () => bloc.add(ChangeQuantityEvent(item, 1))
            : null,
        onRemove: () => _removeLine(context, item),
      ),
    );
  }
}

/// Soft red pill: visible, but calmer than a full red button.
class _ClearAllButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _ClearAllButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton.tonalIcon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: scheme.errorContainer.withValues(alpha: 0.7),
        foregroundColor: scheme.onErrorContainer,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
      label: const Text('Clear All'),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context)
          .textTheme
          .titleMedium
          ?.copyWith(fontWeight: FontWeight.w800),
    );
  }
}

/// "Pickup at Bean & Brew": tells the user how the order works before they
/// pay (order ahead, no delivery), like the store card in Starbucks / Drinkit.
class _PickupCard extends StatelessWidget {
  const _PickupCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: scheme.primary,
              child: Icon(Icons.storefront, color: scheme.onPrimary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pickup at Bean & Brew',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  Text(
                    'Ready in about 10 minutes after you order',
                    style: TextStyle(color: scheme.onPrimaryContainer),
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

/// Subtotal / pickup / total. Pickup is free: the price is the total.
class _Summary extends StatelessWidget {
  final int total;

  const _Summary(this.total);

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    Widget row(String label, String value, {TextStyle? style}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(label, style: style ?? muted)),
              Text(value, style: style ?? muted),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          children: [
            row('Subtotal', formatPrice(total)),
            row('Pickup', 'Free'),
            const Divider(height: 16),
            row(
              'Total',
              formatPrice(total),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sticky bottom bar: the total and the big Checkout button.
class _CheckoutBar extends StatelessWidget {
  final int count;
  final int total;
  final VoidCallback onCheckout;

  const _CheckoutBar({
    required this.count,
    required this.total,
    required this.onCheckout,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 8,
      color: scheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Total ($count)',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  Text(
                    formatPrice(total),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onCheckout,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Checkout'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Empty cart: a friendly picture, a short text and the way back.
class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.local_cafe_outlined,
                size: 52,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Your cart is empty',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Add something tasty from the menu.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.tonal(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Back to menu'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet with the order summary and a "Place order" button.
class _OrderSheet extends StatelessWidget {
  final List<CartItem> items;
  final int total;

  const _OrderSheet({required this.items, required this.total});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Confirm your order',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.storefront, size: 18, color: scheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Pickup at Bean & Brew · about 10 min',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: ShapeDecoration(
                              color: scheme.surfaceContainerHigh,
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              '${item.quantity}x',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${item.drink.name}'
                              '${item.drink.hasSizes ? ' (${item.size.label})' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(formatPrice(item.total)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 24),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  formatPrice(total),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              child: const Text('Place order'),
            ),
          ],
        ),
      ),
    );
  }
}

/// One line of the cart: photo, name, size, price and the stepper.
class _CartLine extends StatelessWidget {
  final CartItem item;
  final VoidCallback onMinus;
  final VoidCallback? onPlus;
  final VoidCallback onRemove;

  const _CartLine({
    required this.item,
    required this.onMinus,
    required this.onPlus,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final drink = item.drink;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      // Opaque: hides the red swipe strip until the line moves.
      color: Theme.of(context).cardTheme.color ?? scheme.surfaceContainerLowest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 76,
                height: 76,
                child: DrinkBanner(drink: drink, iconSize: 30),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    drink.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    drink.hasSizes
                        ? '${item.size.label} · ${item.size.volume} · '
                            '${formatPrice(item.unitPrice)}'
                        : formatPrice(item.unitPrice),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatPrice(item.total),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      // At quantity 1 the "–" becomes a trash can (Remove).
                      QuantityStepper(
                        value: item.quantity,
                        onMinus: onMinus,
                        onPlus: onPlus,
                        onRemove: onRemove,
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
