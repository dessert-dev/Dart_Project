import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/services/session_storage.dart';

/// A fake of the plugin: a map in memory, or an error / a hang on demand.
class _FakeSecure implements FlutterSecureStorage {
  final values = <String, String>{};
  bool fail = false;
  bool hang = false;

  @override
  Future<String?> read({
    required String key,
    dynamic iOptions,
    dynamic aOptions,
    dynamic lOptions,
    dynamic webOptions,
    dynamic mOptions,
    dynamic wOptions,
  }) {
    if (hang) return Completer<String?>().future; // never completes
    if (fail) throw Exception('KeyStore broken');
    return Future.value(values[key]);
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    dynamic iOptions,
    dynamic aOptions,
    dynamic lOptions,
    dynamic webOptions,
    dynamic mOptions,
    dynamic wOptions,
  }) async {
    if (fail) throw Exception('KeyStore broken');
    values[key] = value!;
  }

  @override
  Future<void> delete({
    required String key,
    dynamic iOptions,
    dynamic aOptions,
    dynamic lOptions,
    dynamic webOptions,
    dynamic mOptions,
    dynamic wOptions,
  }) async {
    if (fail) throw Exception('KeyStore broken');
    values.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('save, then read gives the same session; clear removes it', () async {
    final fake = _FakeSecure();
    final storage = SessionStorage(storage: fake);
    await storage.save(const Session(email: 'a@b.kz', token: 'abc'));
    expect(fake.values, {'session_token': 'abc', 'session_email': 'a@b.kz'});

    final read = await storage.read();
    expect(read?.email, 'a@b.kz');
    expect(read?.token, 'abc');

    await storage.clear();
    expect(fake.values, isEmpty);
    expect(await storage.read(), isNull);
  });

  test('read returns null when only half of the session exists', () async {
    final fake = _FakeSecure()..values['session_token'] = 'abc';
    expect(await SessionStorage(storage: fake).read(), isNull);
  });

  test('a broken KeyStore never throws: read is null, save / clear are ok',
      () async {
    final storage = SessionStorage(storage: _FakeSecure()..fail = true);
    expect(await storage.read(), isNull);
    await storage.save(const Session(email: 'a@b.kz', token: 'abc'));
    await storage.clear();
  });

  test('a hanging KeyStore: read gives up after 3 seconds', () async {
    final storage = SessionStorage(storage: _FakeSecure()..hang = true);
    final result = await storage.read();
    expect(result, isNull);
  }, timeout: const Timeout(Duration(seconds: 10)));
}
