import 'package:flutter/foundation.dart';

import 'auth_repository.dart';

/// An explicitly injected development fake. No passwords are retained or logged.
/// Registration only keeps the name/email needed by the verification flow.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.delay = const Duration(milliseconds: 600)}) {
    if (kReleaseMode) throw StateError('Demo auth is unavailable in release.');
  }
  final Duration delay;
  AuthUser? _pending;

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(delay);
    if (normalizeEmail(email) != 'student@astanait.edu.kz' ||
        password != 'Aitu12345!') {
      throw const AuthException('Неверная почта или пароль');
    }
    return const AuthUser(
      name: 'Адильбек Арман',
      email: 'student@astanait.edu.kz',
      group: 'SE-2411',
      studentId: '244367',
    );
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(delay);
    final error = validateEmail(email) ?? validatePassword(password);
    if (error != null) throw AuthException(error);
    if (name.trim().isEmpty) throw const AuthException('Введи имя и фамилию');
    _pending = AuthUser(name: name.trim(), email: normalizeEmail(email));
  }

  AuthUser _registration(String email) {
    final user = _pending;
    if (user == null || user.email != normalizeEmail(email)) {
      throw const AuthException('Сначала создай аккаунт');
    }
    return user;
  }

  @override
  Future<AuthUser> verifyEmail({
    required String email,
    required String code,
  }) async {
    await Future<void>.delayed(delay);
    final user = _registration(email);
    if (code != '123456') {
      throw const AuthException('Неверный код. Попробуй ещё раз.');
    }
    _pending = null;
    return user;
  }

  @override
  Future<void> resendCode({required String email}) async {
    await Future<void>.delayed(delay);
    _registration(email);
  }

  @override
  Future<void> logout() async {
    await Future<void>.delayed(delay);
    _pending = null;
  }
}
