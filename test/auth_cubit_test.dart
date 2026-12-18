import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/blocs/auth/auth_cubit.dart';
import 'package:coffee_house/blocs/auth/auth_state.dart';
import 'package:coffee_house/services/session_storage.dart';

import 'test_helpers.dart';

void main() {
  const ok = AuthSuccess(username: 'Student', email: 'student@narxoz.kz');

  AuthCubit newCubit([FakeSessionStorage? storage, Session? saved]) => AuthCubit(
        storage ?? FakeSessionStorage(),
        savedSession: saved,
        delay: Duration.zero,
      );

  test('initial state is AuthInitial', () async {
    final cubit = newCubit();
    expect(cubit.state, const AuthInitial());
  });

  test('correct credentials: AuthLoading, then AuthSuccess', () async {
    final cubit = newCubit();
    final expectation = expectLater(
      cubit.stream,
      emitsInOrder([const AuthLoading(), ok]),
    );
    await cubit.login('student@narxoz.kz', '123456');
    await expectation;
  });

  test('e-mail is trimmed and lower-cased', () async {
    final cubit = newCubit();
    await cubit.login('  Student@Narxoz.KZ ', '123456');
    expect(cubit.state, ok);
  });

  test('wrong password: AuthLoading, then AuthError', () async {
    final cubit = newCubit();
    final expectation = expectLater(
      cubit.stream,
      emitsInOrder([
        const AuthLoading(),
        const AuthError('Wrong email or password'),
      ]),
    );
    await cubit.login('student@narxoz.kz', 'nope123');
    await expectation;
  });

  test('empty fields: AuthError without loading', () async {
    final cubit = newCubit();
    await cubit.login('', '');
    expect(cubit.state, const AuthError('Enter email and password'));
  });

  test('the delay is real: still loading before it ends', () async {
    final cubit = AuthCubit(
      FakeSessionStorage(),
      delay: const Duration(milliseconds: 50),
    );
    final future = cubit.login('student@narxoz.kz', '123456');
    expect(cubit.state, const AuthLoading());
    await future;
    expect(cubit.state, ok);
  });

  test('login saves e-mail and a random token in secure storage', () async {
    final storage = FakeSessionStorage();
    await newCubit(storage).login('student@narxoz.kz', '123456');
    expect(storage.stored?.email, 'student@narxoz.kz');
    // 32 random bytes as hex text = 64 characters.
    expect(storage.stored?.token, matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('every login gets a different token', () async {
    final first = FakeSessionStorage();
    final second = FakeSessionStorage();
    await newCubit(first).login('student@narxoz.kz', '123456');
    await newCubit(second).login('student@narxoz.kz', '123456');
    expect(first.stored?.token, isNot(second.stored?.token));
  });

  test('the password is stored nowhere (not in prefs, not in the session)',
      () async {
    final prefs = await mockPrefs();
    final storage = FakeSessionStorage();
    await newCubit(storage).login('student@narxoz.kz', '123456');
    expect(prefs.getKeys(), isEmpty);
    expect(storage.stored?.email, isNot(contains('123456')));
    expect(storage.stored?.token, isNot(contains('123456')));
  });

  test('a saved session starts the cubit logged in', () {
    final cubit = newCubit(FakeSessionStorage(loggedInSession), loggedInSession);
    expect(cubit.state, ok);
  });

  test('no saved session (read failed / nothing stored): login screen', () {
    expect(newCubit(FakeSessionStorage(), null).state, const AuthInitial());
  });

  test('failed login saves nothing', () async {
    final storage = FakeSessionStorage();
    await newCubit(storage).login('a@b.kz', 'wrong1');
    expect(storage.saves, 0);
    expect(storage.stored, isNull);
  });

  test('logout: AuthInitial and the stored session is cleared', () async {
    final storage = FakeSessionStorage(loggedInSession);
    final cubit = newCubit(storage, loggedInSession);
    expect(cubit.state, ok);

    await cubit.logout();
    expect(cubit.state, const AuthInitial());
    expect(storage.stored, isNull);
    expect(storage.clears, 1);
  });

  group('Equatable', () {
    test('equal states are ==', () {
      expect(const AuthError('x'), const AuthError('x'));
      expect(const AuthError('x'), isNot(const AuthError('y')));
      expect(const AuthLoading(), const AuthLoading());
      expect(
          ok.hashCode,
          const AuthSuccess(
            username: 'Student',
            email: 'student@narxoz.kz',
          ).hashCode);
    });

    test('emitting an equal state is ignored', () async {
      final cubit = newCubit();
      final states = <AuthState>[];
      final sub = cubit.stream.listen(states.add);
      await cubit.login('', ''); // AuthError(Enter ...)
      await cubit.login('', ''); // equal state: no second emission
      await Future<void>.delayed(Duration.zero);
      expect(states, [const AuthError('Enter email and password')]);
      await sub.cancel();
    });
  });

  test('a second login while loading is ignored', () async {
    final storage = FakeSessionStorage();
    final cubit = AuthCubit(
      storage,
      delay: const Duration(milliseconds: 50),
    );
    final states = <AuthState>[];
    final sub = cubit.stream.listen(states.add);

    final first = cubit.login('student@narxoz.kz', '123456');
    await cubit.login('student@narxoz.kz', '123456'); // double tap
    await first;
    await Future<void>.delayed(Duration.zero);

    expect(states, [const AuthLoading(), ok]);
    expect(storage.saves, 1, reason: 'only one session must be created');
    await sub.cancel();
    await cubit.close();
  });
}
