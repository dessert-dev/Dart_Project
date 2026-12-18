import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../services/session_storage.dart';
import 'auth_state.dart';

/// Login state machine: AuthInitial -> AuthLoading -> AuthSuccess / AuthError.
///
/// A Cubit is a Bloc without events: the UI calls methods ([login],
/// [logout]) and the methods `emit` new states.
class AuthCubit extends Cubit<AuthState> {
  static const demoEmail = 'student@narxoz.kz';
  static const demoPassword = '123456';
  static const demoUsername = 'Student';

  final SessionStorage _sessions;

  /// Simulated network latency (tests pass [Duration.zero]).
  final Duration delay;

  /// [savedSession] was read from secure storage in `main()` BEFORE runApp,
  /// so a returning user starts logged in without a flash of the login screen.
  AuthCubit(
    this._sessions, {
    Session? savedSession,
    this.delay = const Duration(milliseconds: 1500),
  }) : super(
          savedSession == null
              ? const AuthInitial()
              : AuthSuccess(username: demoUsername, email: savedSession.email),
        );

  /// A random 32-byte token as hex text. A real server would return it after
  /// checking the password; this app has no auth backend, so we simulate it.
  static String _newToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> login(String email, String password) async {
    // A second tap while the request runs must not start a second login.
    if (state is AuthLoading) return;
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || password.isEmpty) {
      emit(const AuthError('Enter email and password'));
      return;
    }

    emit(const AuthLoading());
    await Future<void>.delayed(delay); // simulated server request

    if (cleanEmail == demoEmail && password == demoPassword) {
      // Save e-mail + token in the encrypted storage. The password is
      // never stored anywhere.
      await _sessions.save(Session(email: cleanEmail, token: _newToken()));
      emit(const AuthSuccess(username: demoUsername, email: demoEmail));
    } else {
      emit(const AuthError('Wrong email or password'));
    }
  }

  Future<void> logout() async {
    await _sessions.clear();
    emit(const AuthInitial());
  }
}
