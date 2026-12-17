import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/product.dart';

/// An error with a message that is safe to show to the user.
class ApiException implements Exception {
  final String message;

  const ApiException(this.message);

  @override
  String toString() => message;
}

class ProductService {
  /// Menu endpoint: the coffee menu (api/menu.json) hosted on GitHub.
  /// To use the FakeStore demo API instead, run with
  /// `--dart-define=MENU_URL=https://fakestoreapi.com/products`.
  static const String endpoint = String.fromEnvironment(
    'MENU_URL',
    defaultValue:
        'https://raw.githubusercontent.com/dessert-dev/dart_project/main/api/menu.json',
  );

  final http.Client _client;
  final Duration timeout;

  ProductService({
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  // The menu is never cached on disk (LAB 11): offline must show the error + Retry.
  Future<List<Product>> fetchProducts() async {
    try {
      final response = await _client.get(Uri.parse(endpoint)).timeout(timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is! List) {
          throw const ApiException('Unexpected data format from the server');
        }
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(Product.fromJson)
            .toList();
      }
      if (response.statusCode == 404) {
        throw const ApiException('Not found (404): the address is wrong');
      }
      if (response.statusCode >= 500) {
        throw ApiException(
          'Server error (${response.statusCode}): please try again later',
        );
      }
      throw ApiException('Unexpected response (${response.statusCode})');
    } on TimeoutException {
      throw ApiException(
          'Request timed out after ${timeout.inSeconds} seconds');
    } on SocketException {
      // Thrown when there is no network (for example, Airplane mode).
      throw const ApiException('No internet connection');
    } on http.ClientException {
      // The http package's own "could not connect" error (always on web).
      throw const ApiException('No internet connection');
    } on HandshakeException {
      // The secure (HTTPS) connection could not be set up.
      throw const ApiException('Secure connection failed');
    } on IOException {
      // Any other network-level failure: still a friendly message.
      throw const ApiException('Network error: please try again');
    } on FormatException {
      throw const ApiException('Could not read the server response');
    } on TypeError {
      // A field in the JSON has an unexpected type.
      throw const ApiException('Could not read the server response');
    }
  }

  void close() => _client.close();
}
