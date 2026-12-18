import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import '../blocs/cart/cart_bloc.dart';
import '../blocs/cart/cart_event.dart';
import '../models/drink.dart';
import '../models/order.dart';
import '../providers/orders_provider.dart';
import '../utils/date_format.dart';
import '../utils/snackbar.dart';
import '../widgets/clear_all.dart';
import '../widgets/swipe_delete_background.dart';
import 'cart_screen.dart';

/// Every placed order, newest first, with "Order again". One order is
/// deleted with a swipe to the left or its trash button, all of them with
/// Clear All; UNDO works for both, like everywhere else in the app.
class OrderHistoryScreen extends StatelessWidget {
  const OrderHistoryScreen({super.key});

  void _orderAgain(BuildContext context, Order order) {
    context.read<CartBloc>().add(AddItemsEvent(order.items));
    showSnack(
      context,
      'Order #${order.number} added to cart',
      actionLabel: 'CART',
      onAction: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const CartScreen()),
      ),
    );
  }

  void _delete(BuildContext context, Order order) {
    final orders = context.read<OrdersProvider>();
    final removed = orders.remove(order.id);
    if (removed == null) return;
    showSnack(
      context,
      'Order #${order.number} deleted',
      actionLabel: 'UNDO',
      onAction: () => orders.restore(removed.order, removed.index),
    );
  }

  /// Asks first (Cancel / Clear); after Clear there is still UNDO.
  Future<void> _clearAll(BuildContext context) async {
    final orders = context.read<OrdersProvider>();
    final count = orders.orders.length;
    final ok = await confirmClearAll(
      context,
      title: 'Clear order history?',
      message: count == 1
          ? 'Your past order will be deleted from the history.'
          : 'All $count past orders will be deleted from the history.',
      icon: Icons.receipt_long_outlined,
      confirmKey: const ValueKey('confirmClearHistory'),
    );
    if (!ok || !context.mounted) return;
    final old = orders.clear();
    showSnack(
      context,
      'Order history cleared',
      actionLabel: 'UNDO',
      onAction: () => orders.restoreAll(old),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersProvider>().orders;

    return Scaffold(
      appBar: AppBar(title: const Text('Order history')),
      body: SafeArea(
        child: orders.isEmpty
            ? const _EmptyHistory()
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    // item 0 = "3 orders ...... [Clear All]", like the cart
                    itemCount: orders.length + 1,
                    separatorBuilder: (_, index) =>
                        SizedBox(height: index == 0 ? 0 : 12),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return SectionHeader(
                          countLabel(orders.length, 'order'),
                          onClearAll: () => _clearAll(context),
                        );
                      }
                      final order = orders[index - 1];
                      return Dismissible(
                        key: ValueKey(order.id),
                        direction: DismissDirection.endToStart,
                        background: SwipeDeleteBackground(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        onDismissed: (_) => _delete(context, order),
                        child: _OrderCard(
                          order: order,
                          onOrderAgain: () => _orderAgain(context, order),
                          onDelete: () => _delete(context, order),
                        ),
                      );
                    },
                  ),
                ),
              ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Order order;
  final VoidCallback onOrderAgain;
  final VoidCallback onDelete;

  const _OrderCard({
    required this.order,
    required this.onOrderAgain,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // "Order #0123 / date ........ [trash]", like a journal row.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order #${order.number}',
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatDateTime(order.createdAt),
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey('deleteOrder_${order.id}'),
                  tooltip: 'Delete order',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${item.quantity} x ${item.drink.name}'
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
            const Divider(height: 20),
            // Full width, so "Order again" sits on the right edge (a Wrap
            // alone is only as wide as its children).
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    'Total ${formatPrice(order.total)}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onOrderAgain,
                    icon: const Icon(Icons.replay),
                    label: const Text('Order again'),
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

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 12),
            const Text(
              'No orders yet.\nYour placed orders will appear here.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
