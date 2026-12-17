import 'package:flutter/material.dart';

import '../models/product.dart';
import '../services/product_service.dart';
import '../widgets/error_view.dart';
import 'product_detail_screen.dart';

enum _LinkState { loading, found, notFound, error }

/// Opened by a deep link `narxoz://store/product/<id>`: the link carries
/// only the id, so the menu is loaded first (same 3 states as the menu
/// screen: spinner -> content -> error with Retry).
class ProductLinkScreen extends StatefulWidget {
  final int productId;

  /// Injectable for tests (fake HTTP client).
  final ProductService? service;

  const ProductLinkScreen({super.key, required this.productId, this.service});

  @override
  State<ProductLinkScreen> createState() => _ProductLinkScreenState();
}

class _ProductLinkScreenState extends State<ProductLinkScreen> {
  late final ProductService _service;
  _LinkState _state = _LinkState.loading;
  Product? _product;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ProductService();
    _load();
  }

  @override
  void dispose() {
    // Close only a client that this screen created itself.
    if (widget.service == null) _service.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _state = _LinkState.loading); // Retry: back to the spinner
    try {
      final products = await _service.fetchProducts();
      if (!mounted) return; // the user left while we were waiting
      final matches = products.where((p) => p.id == widget.productId);
      setState(() {
        _product = matches.isEmpty ? null : matches.first;
        _state = _product == null ? _LinkState.notFound : _LinkState.found;
      });
    } on ApiException catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail('Something went wrong');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _state = _LinkState.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final product = _product;
    // On success return the detail screen itself (it has its own AppBar
    // with a back button), so there are no two nested AppBars.
    if (_state == _LinkState.found && product != null) {
      return ProductDetailScreen(product: product);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Bean & Brew')),
      body: SafeArea(
        child: switch (_state) {
          _LinkState.notFound => _NotFound(
              // The link was pushed on top of the menu, so this goes back to it.
              onBack: () => Navigator.of(context).popUntil((r) => r.isFirst),
            ),
          _LinkState.error => ErrorView(message: _error, onRetry: _load),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  final VoidCallback onBack;

  const _NotFound({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 72,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            const Text(
              'Product not found',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'This product is no longer on the menu.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onBack, child: const Text('Back to menu')),
          ],
        ),
      ),
    );
  }
}
