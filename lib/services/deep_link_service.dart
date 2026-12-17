import 'package:app_links/app_links.dart';

/// Deep links of the app: `narxoz://store/product/<id>` (the same link the
/// Share sheet shows, see Product.deepLink).
class DeepLinkService {
  const DeepLinkService();

  /// Every link that opens the app. In app_links 7.x this stream already
  /// delivers the link that STARTED the app (cold start), so we must NOT
  /// also call getInitialLink(): the same link would be handled twice.
  /// Tests override this getter with their own stream.
  Stream<Uri> get links => AppLinks().uriLinkStream;

  /// The product id of a valid product link, otherwise null.
  /// Pure function (no plugin involved), so it is easy to unit-test.
  static int? productIdFrom(Uri uri) {
    if (uri.scheme.toLowerCase() != 'narxoz') return null;
    if (uri.host.toLowerCase() != 'store') return null;

    // '/product/5/' gives ['product', '5', '']: drop one trailing slash.
    final parts = [...uri.pathSegments];
    if (parts.isNotEmpty && parts.last.isEmpty) parts.removeLast();
    if (parts.length != 2 || parts[0] != 'product') return null;

    // Digits only: int.tryParse alone would also accept '+5' and '-5'.
    if (!RegExp(r'^\d+$').hasMatch(parts[1])) return null;
    final id = int.tryParse(parts[1]);
    return (id != null && id > 0) ? id : null;
  }
}
