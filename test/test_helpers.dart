import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:coffee_house/main.dart';
import 'package:coffee_house/services/deep_link_service.dart';
import 'package:coffee_house/services/product_service.dart';
import 'package:coffee_house/services/session_storage.dart';

/// A user who is already logged in (skips the login screen).
const loggedInSession = Session(email: 'student@narxoz.kz', token: 'test-token');

Future<SharedPreferences> mockPrefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// In-memory replacement of [SessionStorage]: tests never touch the
/// platform channel of flutter_secure_storage.
class FakeSessionStorage implements SessionStorage {
  Session? stored;
  int saves = 0;
  int clears = 0;

  FakeSessionStorage([this.stored]);

  @override
  Future<Session?> read() async => stored;

  @override
  Future<void> save(Session session) async {
    saves++;
    stored = session;
  }

  @override
  Future<void> clear() async {
    clears++;
    stored = null;
  }
}

/// Deep link source controlled by the test: call [emit] to "open a link".
class FakeDeepLinkService extends DeepLinkService {
  final _controller = StreamController<Uri>.broadcast();

  FakeDeepLinkService();

  @override
  Stream<Uri> get links => _controller.stream;

  void emit(String link) => _controller.add(Uri.parse(link));
}

/// The whole app wired with fakes (no platform channels). Pass [session]
/// to start logged in, like a user with a saved token.
CoffeeApp testApp(
  SharedPreferences prefs, {
  Session? session,
  SessionStorage? storage,
  ProductService? productService,
  DeepLinkService? deepLinks,
  Duration authDelay = const Duration(milliseconds: 1500),
}) {
  return CoffeeApp(
    prefs: prefs,
    sessionStorage: storage ?? FakeSessionStorage(session),
    savedSession: session,
    productService: productService,
    deepLinkService: deepLinks ?? FakeDeepLinkService(),
    authDelay: authDelay,
  );
}
