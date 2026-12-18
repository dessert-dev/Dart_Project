import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/cart/cart_bloc.dart';
import '../blocs/cart/cart_event.dart';
import '../models/drink.dart';
import '../models/product.dart';
import '../providers/favorites_provider.dart';
import '../utils/snackbar.dart';
import '../widgets/image_carousel.dart';
import '../widgets/share_sheet.dart';
import 'cart_screen.dart';

/// Detail (Hero + photo carousel + Share) with the coffee_house detail
/// features: favorite button, badge, tags, S / M / L size, quantity and a
/// sticky "Add to cart" bar connected to the global cart.
class ProductDetailScreen extends StatefulWidget {
  final Product product;

  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  DrinkSize _size = DrinkSize.small;
  int _quantity = 1;

  Product get _p => widget.product;

  /// Built once: the product never changes while this screen is open.
  late final Drink _drink = _p.toDrink();
  int get _unitPrice => _drink.priceFor(_size);

  void _addToCart() {
    context.read<CartBloc>().add(
          AddProductEvent(_p, size: _size, quantity: _quantity),
        );
    showSnack(
      context,
      '${_p.title} x$_quantity added to cart',
      actionLabel: 'CART',
      onAction: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const CartScreen()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isFavorite = context.watch<FavoritesProvider>().isFavorite(_p.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Product details'),
        actions: [
          IconButton(
            tooltip: 'Share',
            onPressed: () => showShareSheet(context, _p),
            icon: const Icon(Icons.share),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ImageCarousel(
                    product: _p,
                    overlays: [
                      Positioned(
                        top: 12,
                        left: 12,
                        child: IconButton.filledTonal(
                          tooltip: isFavorite
                              ? 'Remove from favorites'
                              : 'Add to favorites',
                          onPressed: () =>
                              context.read<FavoritesProvider>().toggle(_p.id),
                          icon: Icon(
                            isFavorite ? Icons.favorite : Icons.favorite_border,
                            color: isFavorite ? Colors.red : null,
                          ),
                        ),
                      ),
                      if (_p.badge != null)
                        Positioned(
                          left: 12,
                          bottom: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _p.badge!,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: _drink.color,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Category badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _p.category.toUpperCase(),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Title + price
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                _p.title,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              formatPrice(_unitPrice),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Rating + reviews + calories
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = 0; i < 5; i++)
                                  Icon(
                                    i < _p.rating.round()
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    color: const Color(0xFFE0A100),
                                    size: 20,
                                  ),
                              ],
                            ),
                            Text(
                              '${_p.rating.toStringAsFixed(1)}  -  ${_p.reviewCount} reviews',
                            ),
                            if (_p.calories > 0) Text('${_p.calories} kcal'),
                          ],
                        ),

                        if (_p.tags.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final tag in _p.tags) Chip(label: Text(tag)),
                            ],
                          ),
                        ],
                        const SizedBox(height: 20),

                        // Size picker (drinks only)
                        if (_p.hasSizes) ...[
                          const Text(
                            'Size',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SegmentedButton<DrinkSize>(
                            showSelectedIcon: false,
                            segments: [
                              for (final s in DrinkSize.values)
                                ButtonSegment<DrinkSize>(
                                  value: s,
                                  label: Text(s.label),
                                ),
                            ],
                            selected: {_size},
                            onSelectionChanged: (selection) =>
                                setState(() => _size = selection.first),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _size.volume,
                            style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant),
                          ),
                          const SizedBox(height: 20),
                        ],

                        // Quantity
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Quantity',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton.outlined(
                              tooltip: 'Decrease quantity',
                              onPressed: _quantity > 1
                                  ? () => setState(() => _quantity--)
                                  : null,
                              icon: const Icon(Icons.remove),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Text(
                                '$_quantity',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton.outlined(
                              tooltip: 'Increase quantity',
                              onPressed: _quantity < 10
                                  ? () => setState(() => _quantity++)
                                  : null,
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        const Text(
                          'Description',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _p.description,
                          style: const TextStyle(fontSize: 15, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),

      // Sticky bottom action bar
      bottomNavigationBar: Material(
        elevation: 8,
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('addToCart'),
                    onPressed: _addToCart,
                    icon: const Icon(Icons.add_shopping_cart),
                    label: Text(
                      'Add to Cart  ${formatPrice(_unitPrice * _quantity)}',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
