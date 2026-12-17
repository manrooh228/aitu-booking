class AuthUser {
  const AuthUser({
    required this.name,
    required this.email,
    this.group,
    this.studentId,
    this.photoUrl,
  });
  final String name;
  final String email;
  final String? group;
  final String? studentId;
  final String? photoUrl;
}

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;
}

String normalizeEmail(String email) => email.trim().toLowerCase();

String? validateEmail(String? value) {
  final email = normalizeEmail(value ?? '');
  if (!RegExp(r'^[a-z0-9.!#$%&\x27*+/=?^_`{|}~-]+@astanait\.edu\.kz$')
      .hasMatch(email)) {
    return 'Используй почту @astanait.edu.kz';
  }
  return null;
}

String? validatePassword(String? value) =>
    (value ?? '').length < 8 ? 'Минимум 8 символов' : null;

abstract class AuthRepository {
  Future<AuthUser> login({required String email, required String password});
  Future<void> register({
    required String name,
    required String email,
    required String password,
  });
  Future<AuthUser> verifyEmail({required String email, required String code});
  Future<void> resendCode({required String email});
  Future<void> logout();
}

/// Fail closed until a real repository is supplied. Never falls back to demo.
class UnconfiguredAuthRepository implements AuthRepository {
  Never _unavailable() =>
      throw const AuthException('Авторизация пока не подключена.');
  @override
  Future<AuthUser> login({
    required String email,
    required String password,
  }) async => _unavailable();
  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async => _unavailable();
  @override
  Future<AuthUser> verifyEmail({
    required String email,
    required String code,
  }) async => _unavailable();
  @override
  Future<void> resendCode({required String email}) async => _unavailable();
  @override
  Future<void> logout() async => _unavailable();
}
