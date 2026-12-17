import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/services/deep_link_service.dart';

void main() {
  const table = <String, int?>{
    // valid
    'narxoz://store/product/5': 5,
    'narxoz://store/product/123': 123,
    'narxoz://store/product/5/': 5, // trailing slash
    'NARXOZ://STORE/product/7': 7, // scheme and host: any case
    // wrong scheme / host / path
    'https://store/product/5': null,
    'http://localhost:8080/': null,
    'narxoz://shop/product/5': null,
    'narxoz://store/products/5': null,
    'narxoz://store/product': null,
    'narxoz://store/product/': null,
    'narxoz://store/': null,
    'narxoz://store': null,
    'narxoz://store/product/5/extra': null,
    // bad ids
    'narxoz://store/product/0': null,
    'narxoz://store/product/-3': null,
    'narxoz://store/product/+3': null,
    'narxoz://store/product/abc': null,
    'narxoz://store/product/5.5': null,
    'narxoz://store/product/99999999999999999999': null, // too big for int
  };

  table.forEach((link, expected) {
    test('$link -> $expected', () {
      expect(DeepLinkService.productIdFrom(Uri.parse(link)), expected);
    });
  });

  test('an empty uri is not a product link', () {
    expect(DeepLinkService.productIdFrom(Uri()), isNull);
  });
}
