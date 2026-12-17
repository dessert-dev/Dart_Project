import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/auth/auth_cubit.dart';
import '../blocs/auth/auth_state.dart';
import '../screens/product_link_screen.dart';
import '../services/deep_link_service.dart';
import '../services/product_service.dart';

/// Listens to `narxoz://store/product/<id>` links and opens that product.
///
/// It sits ABOVE MaterialApp, so it cannot use Navigator.of(context):
/// it pushes through the [navigatorKey] given to MaterialApp instead.
class DeepLinkHandler extends StatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final DeepLinkService service;
  final ProductService? productService;
  final Widget child;

  const DeepLinkHandler({
    super.key,
    required this.navigatorKey,
    required this.child,
    this.service = const DeepLinkService(),
    this.productService,
  });

  @override
  State<DeepLinkHandler> createState() => _DeepLinkHandlerState();
}

class _DeepLinkHandlerState extends State<DeepLinkHandler> {
  StreamSubscription<Uri>? _subscription;

  /// A link that arrived while logged out: opened right after the login.
  int? _pendingId;

  @override
  void initState() {
    super.initState();
    try {
      _subscription = widget.service.links.listen(
        _onLink,
        // A broken link stream must never crash the app: just ignore it.
        onError: (Object _) {},
        cancelOnError: false,
      );
    } catch (_) {
      // e.g. a platform without link support: the app works without it.
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _onLink(Uri uri) {
    final id = DeepLinkService.productIdFrom(uri);
    if (id == null) return; // not a product link (or garbage): ignore
    if (context.read<AuthCubit>().state is AuthSuccess) {
      _open(id);
    } else {
      _pendingId = id; // log in first, then open it
    }
  }

  /// Pushes after the current frame: on a cold start the Navigator does not
  /// exist yet when the link arrives, and after a login the login screen
  /// must first finish its own pushReplacement to the menu (so Back leads
  /// to the menu).
  void _open(int id, {int attempt = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final navigator = widget.navigatorKey.currentState;
      if (navigator == null) {
        if (attempt < 5) _open(id, attempt: attempt + 1); // not built yet
        return;
      }
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => ProductLinkScreen(
            productId: id,
            service: widget.productService,
          ),
        ),
      );
    });
    // Make sure a frame happens, so the callback above really runs.
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthCubit, AuthState>(
      listenWhen: (previous, current) =>
          previous is! AuthSuccess && current is AuthSuccess,
      listener: (context, state) {
        final id = _pendingId;
        if (id == null) return;
        _pendingId = null;
        _open(id);
      },
      child: widget.child,
    );
  }
}
