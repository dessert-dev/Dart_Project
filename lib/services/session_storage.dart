import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A saved login: who is logged in and the session token of that login.
/// Immutable: the fields never change after creation.
@immutable
class Session {
  final String email;
  final String token;

  const Session({required this.email, required this.token});
}

/// Keeps the session in the platform's encrypted storage
/// (Android KeyStore / iOS Keychain) through `flutter_secure_storage`.
/// SharedPreferences is plain text, so a token must never go there.
///
/// Every method swallows errors: a broken KeyStore must never block or
/// crash the app. The worst case is that the user logs in again.
class SessionStorage {
  static const _tokenKey = 'session_token';
  static const _emailKey = 'session_email';

  final FlutterSecureStorage _storage;

  /// [storage] is injectable so tests can pass a fake.
  const SessionStorage({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  /// The saved session, or null (nothing saved, broken storage, timeout).
  /// The 3 s limit keeps a hanging KeyStore from freezing app start-up.
  Future<Session?> read() async {
    try {
      final token = await _storage
          .read(key: _tokenKey)
          .timeout(const Duration(seconds: 3));
      final email = await _storage
          .read(key: _emailKey)
          .timeout(const Duration(seconds: 3));
      if (token == null || token.isEmpty || email == null || email.isEmpty) {
        return null;
      }
      return Session(email: email, token: token);
    } catch (e) {
      debugPrint('SessionStorage.read failed: ${e.runtimeType}');
      return null;
    }
  }

  Future<void> save(Session session) async {
    try {
      await _storage.write(key: _tokenKey, value: session.token);
      await _storage.write(key: _emailKey, value: session.email);
    } catch (e) {
      // Never print the token itself, only the kind of error.
      debugPrint('SessionStorage.save failed: ${e.runtimeType}');
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _emailKey);
    } catch (e) {
      debugPrint('SessionStorage.clear failed: ${e.runtimeType}');
    }
  }
}
