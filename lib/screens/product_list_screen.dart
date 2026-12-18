import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/cart/cart_bloc.dart';
import '../blocs/cart/cart_event.dart';
import '../blocs/cart/cart_state.dart';
import '../models/drink.dart';
import '../models/product.dart';
import '../models/sort_mode.dart';
import '../providers/favorites_provider.dart';
import '../services/product_service.dart';
import '../utils/snackbar.dart';
import '../widgets/cart_bar.dart';
import '../widgets/catalog_grid_card.dart';
import '../widgets/catalog_header.dart';
import '../widgets/catalog_list_tile.dart';
import '../widgets/empty_favorites.dart';
import '../widgets/error_view.dart';
import '../widgets/no_results.dart';
import '../widgets/size_picker_sheet.dart';
import '../widgets/swipe_favorite_background.dart';
import 'cart_screen.dart';
import 'product_detail_screen.dart';
import 'profile_screen.dart';

/// The 3 production UI states of the cloud feed.
enum LoadState { loading, success, error }

/// The home screen: the ONE coffee menu, loaded from the cloud (LAB 10).
///
/// Data comes from the REST API (loading / feed / error + Retry), and the feed
/// has every catalog feature: list / grid, debounced search, category chips,
/// favorites, sorting, swipe right = favorite, swipe left (Favorites view only) = remove + UNDO, size sheet,
/// quick add-to-cart toggle and the live cart badge.
class ProductListScreen extends StatefulWidget {
  /// Injectable so tests can pass a service with a fake HTTP client.
  final ProductService? service;

  const ProductListScreen({super.key, this.service});

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  late final ProductService _service;
  final _searchController = TextEditingController();
  Timer? _debounce;

  LoadState _state = LoadState.loading;
  String _error = '';

  List<Product> _products = []; // the last server response (same for all)

  String _query = '';
  String _category = 'All';
  bool _onlyFavorites = false;
  bool _isGrid = false;
  SortMode _sort = SortMode.featured;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ProductService();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    if (widget.service == null) _service.close();
    super.dispose();
  }

  // ---------- network ----------

  /// Loads the feed. [showSpinner] is false for pull-to-refresh, where the
  /// RefreshIndicator already shows its own progress.
  // NOTE (LAB 10 / 11): the menu is deliberately NOT cached on disk, so
  // airplane mode still shows the error screen with Retry.
  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) setState(() => _state = LoadState.loading);
    try {
      final products = await _service.fetchProducts();
      if (!mounted) return;
      setState(() {
        _products = products;
        if (!_categories.contains(_category)) _category = 'All';
        _state = LoadState.success;
      });
      if (!showSpinner) showSnack(context, 'Menu updated');
    } on ApiException catch (e) {
      _fail(e.message, silent: !showSpinner);
    } catch (_) {
      _fail('Something went wrong', silent: !showSpinner);
    }
  }

  void _fail(String message, {required bool silent}) {
    if (!mounted) return;
    if (silent && _products.isNotEmpty) {
      // Keep the old list on screen and just tell the user.
      showSnack(context, message);
      return;
    }
    setState(() {
      _error = message;
      _state = LoadState.error;
    });
  }

  // ---------- derived data ----------

  /// Chips are built from the loaded data, so they fit any API.
  List<String> get _categories => [
        'All',
        ...{for (final p in _products) p.category},
      ];

  List<Product> _visibleFor(FavoritesProvider favorites) {
    final q = _query.toLowerCase();
    final result = _products.where((p) {
      final matchesCategory = _category == 'All' || p.category == _category;
      final matchesFavorite = !_onlyFavorites || favorites.isFavorite(p.id);
      final matchesQuery = q.isEmpty ||
          p.title.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q) ||
          p.tags.any((t) => t.toLowerCase().contains(q));
      return matchesCategory && matchesFavorite && matchesQuery;
    }).toList();

    switch (_sort) {
      case SortMode.featured:
        break;
      case SortMode.priceLow:
        result.sort((a, b) => a.price.compareTo(b.price));
      case SortMode.priceHigh:
        result.sort((a, b) => b.price.compareTo(a.price));
      case SortMode.rating:
        result.sort((a, b) => b.rating.compareTo(a.rating));
      case SortMode.name:
        // Case-insensitive: "affogato" must not land after "Zebra Cake".
        result.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
    }
    return result;
  }

  // ---------- helpers ----------

  /// "Good morning" ... like the home screen of the Starbucks app.
  static String _greeting(DateTime now) => switch (now.hour) {
        >= 5 && < 12 => 'Good morning',
        >= 12 && < 18 => 'Good afternoon',
        _ => 'Good evening',
      };

  /// "Add to Cart" toggle of the card button: in the cart -> remove every
  /// size, with UNDO; otherwise -> [_addToCart].
  Future<void> _toggleCart(Product product) async {
    final bloc = context.read<CartBloc>();
    final drink = product.toDrink();

    if (bloc.state.contains(drink.id)) {
      // Copy of the cart BEFORE the removal: UNDO restores it exactly.
      final backup = bloc.state.items;
      bloc.add(RemoveProductEvent(drink.id));
      showSnack(
        context,
        '${drink.name} removed from cart',
        actionLabel: 'UNDO',
        onAction: () => bloc.add(RestoreCartEvent(backup)),
      );
      return;
    }
    await _addToCart(product);
  }

  /// Adds one more: products with sizes -> S / M / L sheet first; others ->
  /// right away. Never removes (used by the swipe, where a toggle would be
  /// a surprise).
  Future<void> _addToCart(Product product) async {
    final bloc = context.read<CartBloc>();
    final drink = product.toDrink();
    var size = DrinkSize.small;
    if (drink.hasSizes) {
      final picked = await showSizePicker(context, drink);
      if (picked == null || !mounted) return;
      size = picked;
    }

    bloc.add(AddProductEvent(product, size: size));
    showSnack(
      context,
      drink.hasSizes
          ? '${drink.name} (${size.label}) added to cart'
          : '${drink.name} added to cart',
      actionLabel: 'CART',
      onAction: _openCart,
    );
  }

  /// Favorites view only: removes the product from favorites, with UNDO.
  void _removeFavorite(Product item, FavoritesProvider favorites) {
    if (favorites.isFavorite(item.id)) favorites.toggle(item.id);
    showSnack(
      context,
      '${item.title} removed from favorites',
      actionLabel: 'UNDO',
      onAction: () {
        if (!favorites.isFavorite(item.id)) favorites.toggle(item.id);
      },
    );
  }

  /// Filters 300 ms after the user stops typing; clearing is immediate.
  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = query);
    });
  }

  void _clearQuery() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() => _query = '');
  }

  void _clearFilters() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {
      _query = '';
      _category = 'All';
      _onlyFavorites = false;
    });
  }

  // ---------- navigation ----------

  void _openDetail(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ProductDetailScreen(product: product),
      ),
    );
  }

  void _openProfile() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
    );
  }

  void _openCart() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const CartScreen()),
    );
  }

  // ---------- list / grid ----------

  /// Swipe actions, like in mail apps (each strip shows an icon + a word):
  /// * whole menu: right = favorite on / off, left = quick add to cart;
  ///   the row always springs back, the menu itself is never changed.
  /// * Favorites view: left = remove from favorites (with UNDO). A broken
  ///   heart, not a trash can: the product stays on the menu.
  Widget _dismissible(
    Product item,
    Widget child,
    FavoritesProvider favorites, {
    BorderRadius? radius,
  }) {
    if (_onlyFavorites) {
      return Dismissible(
        key: ValueKey(item.id), // stable unique key, NOT the list index
        direction: DismissDirection.endToStart,
        background: SwipeUnfavoriteBackground(borderRadius: radius),
        onDismissed: (_) => _removeFavorite(item, favorites),
        child: child,
      );
    }
    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.horizontal,
      background: SwipeFavoriteBackground(
        isFavorite: favorites.isFavorite(item.id),
        borderRadius: radius,
      ),
      secondaryBackground: SwipeAddToCartBackground(borderRadius: radius),
      // Half the width is too far for a quick action.
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.3,
        DismissDirection.endToStart: 0.3,
      },
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          favorites.toggle(item.id);
        } else {
          // Not awaited: the row springs back while the size sheet opens.
          _addToCart(item);
        }
        return false; // spring back, nothing is removed
      },
      child: child,
    );
  }

  void _onHeart(Product item, FavoritesProvider favorites) => _onlyFavorites
      ? _removeFavorite(item, favorites)
      : favorites.toggle(item.id);

  Widget _buildList(
    List<Product> items,
    CartState cart,
    FavoritesProvider favorites,
  ) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the floating "View cart" bar under the last row.
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: items.length,
      separatorBuilder: (context, index) =>
          const Divider(height: 1, indent: 122),
      itemBuilder: (context, index) {
        final item = items[index];
        final drink = item.toDrink();
        return _dismissible(
          item,
          CatalogListTile(
            drink: drink,
            heroTag: 'product_image_${item.id}',
            isFavorite: favorites.isFavorite(item.id),
            onTap: () => _openDetail(item),
            onFavorite: () => _onHeart(item, favorites),
            cartCount: cart.countOf(drink.id),
            onToggleCart: () => _toggleCart(item),
          ),
          favorites,
        );
      },
    );
  }

  Widget _buildGrid(
    List<Product> items,
    CartState cart,
    FavoritesProvider favorites,
  ) {
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.66,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final drink = item.toDrink();
        return _dismissible(
          item,
          CatalogGridCard(
            drink: drink,
            heroTag: 'product_image_${item.id}',
            isFavorite: favorites.isFavorite(item.id),
            onTap: () => _openDetail(item),
            onFavorite: () => _onHeart(item, favorites),
            cartCount: cart.countOf(drink.id),
            onToggleCart: () => _toggleCart(item),
          ),
          favorites,
          radius: BorderRadius.circular(20),
        );
      },
    );
  }

  /// State 2 of 3: the feed with every catalog feature.
  Widget _buildSuccess(CartState cart, FavoritesProvider favorites) {
    final visible = _visibleFor(favorites);

    return Column(
      children: [
        CatalogHeader(
          controller: _searchController,
          category: _category,
          onlyFavorites: _onlyFavorites,
          categories: _categories,
          shown: visible.length,
          total: _products.length,
          hint: 'Search the menu',
          onQueryChanged: _onQueryChanged,
          onClearQuery: _clearQuery,
          onCategory: (c) => setState(() => _category = c),
          onFavorites: (v) => setState(() => _onlyFavorites = v),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: RefreshIndicator(
              key: ValueKey(_isGrid),
              onRefresh: () => _load(showSpinner: false),
              child: _onlyFavorites && favorites.ids.isEmpty
                  ? EmptyFavorites(
                      onBrowse: () => setState(() => _onlyFavorites = false),
                    )
                  : visible.isEmpty
                      ? NoResults(onClear: _clearFilters)
                      : (_isGrid
                          ? _buildGrid(visible, cart, favorites)
                          : _buildList(visible, cart, favorites)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartBloc>().state;
    final favorites = context.watch<FavoritesProvider>();
    final showTools = _state == LoadState.success;

    return Scaffold(
      // The list scrolls under the floating cart bar.
      extendBody: true,
      bottomNavigationBar: showTools ? CartBar(onTap: _openCart) : null,
      appBar: AppBar(
        toolbarHeight: 64,
        // scaleDown: on a 320 px phone with big text the title shrinks
        // instead of overflowing next to the four action buttons.
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _greeting(DateTime.now()),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const Text(
                'Bean & Brew',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ),
        actions: [
          if (showTools) ...[
            PopupMenuButton<SortMode>(
              tooltip: 'Sort',
              icon: const Icon(Icons.sort),
              initialValue: _sort,
              onSelected: (mode) => setState(() => _sort = mode),
              itemBuilder: (context) => [
                for (final mode in SortMode.values)
                  PopupMenuItem<SortMode>(
                    value: mode,
                    child: Row(
                      children: [
                        Icon(mode.icon, size: 20),
                        const SizedBox(width: 12),
                        Flexible(child: Text(mode.label)),
                      ],
                    ),
                  ),
              ],
            ),
            IconButton(
              tooltip: _isGrid ? 'Show list' : 'Show grid',
              onPressed: () => setState(() => _isGrid = !_isGrid),
              icon: Icon(_isGrid ? Icons.view_list : Icons.grid_view),
            ),
          ],
          IconButton(
            tooltip: 'Cart',
            onPressed: _openCart,
            // Live counter: only the badge rebuilds, and only when count changes.
            icon: BlocBuilder<CartBloc, CartState>(
              buildWhen: (a, b) => a.count != b.count,
              builder: (context, state) => Badge(
                isLabelVisible: state.count > 0,
                label: Text('${state.count}'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
          ),
          // The profile is the last icon, in the corner (as in most apps).
          IconButton(
            tooltip: 'Profile & Notes',
            onPressed: _openProfile,
            icon: const Icon(Icons.person_outline),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: switch (_state) {
              LoadState.loading => const Center(
                  child: CircularProgressIndicator(),
                ),
              LoadState.error => ErrorView(message: _error, onRetry: _load),
              LoadState.success => _buildSuccess(cart, favorites),
            },
          ),
        ),
      ),
    );
  }
}
