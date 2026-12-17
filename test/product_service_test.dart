import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:coffee_house/services/product_service.dart';

final _sample = jsonEncode([
  {
    'id': 1,
    'title': 'Latte',
    'price': 109.95,
    'description': 'Milk coffee',
    'category': 'Coffee',
    'image': 'https://example.com/a.png',
    'rating': {'rate': 3.9, 'count': 120},
  },
  {
    'id': 5,
    'title': 'Cheesecake',
    'price': 695,
    'description': 'Sweet',
    'category': 'Dessert',
    'image': 'https://example.com/b.png',
    'rating': {'rate': 3, 'count': 400},
  },
]);

ProductService _serviceWith(
  Future<http.Response> Function() respond, {
  Duration timeout = const Duration(seconds: 10),
}) {
  return ProductService(
    client: MockClient((request) => respond()),
    timeout: timeout,
  );
}

void main() {
  test('200 returns parsed products', () async {
    final service = _serviceWith(() async => http.Response(_sample, 200));
    final products = await service.fetchProducts();
    expect(products.length, 2);
    expect(products[1].price, 695.0);
  });

  test('404 throws ApiException', () async {
    final service = _serviceWith(() async => http.Response('', 404));
    await expectLater(service.fetchProducts(), throwsA(isA<ApiException>()));
  });

  test('500 throws ApiException with the status code', () async {
    final service = _serviceWith(() async => http.Response('', 500));
    await expectLater(
      service.fetchProducts(),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', contains('500')),
      ),
    );
  });

  test('timeout throws ApiException', () async {
    final service = _serviceWith(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return http.Response('[]', 200);
    }, timeout: const Duration(milliseconds: 50));
    await expectLater(
      service.fetchProducts(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          contains('timed out'),
        ),
      ),
    );
  });

  test('no network throws an offline ApiException', () async {
    final service = _serviceWith(
      () async => throw http.ClientException('no network'),
    );
    await expectLater(
      service.fetchProducts(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          contains('internet'),
        ),
      ),
    );
  });

  test('invalid JSON throws ApiException', () async {
    final service = _serviceWith(() async => http.Response('not json', 200));
    await expectLater(service.fetchProducts(), throwsA(isA<ApiException>()));
  });

  test('SocketException becomes "No internet connection"', () async {
    final service = _serviceWith(
      () async => throw const SocketException('Failed host lookup'),
    );
    await expectLater(
      service.fetchProducts(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'No internet connection',
        ),
      ),
    );
  });

  test('HandshakeException and other IOExceptions are friendly too', () async {
    for (final error in [
      const HandshakeException('bad certificate'),
      const FileSystemException('disk'),
    ]) {
      final service = _serviceWith(() async => throw error);
      await expectLater(
        service.fetchProducts(),
        throwsA(isA<ApiException>()),
      );
    }
  });

  test('a field with the wrong type becomes an ApiException', () async {
    final service = _serviceWith(
      () async => http.Response('[{"id": "x"}]', 200),
    );
    await expectLater(service.fetchProducts(), throwsA(isA<ApiException>()));
  });
}
