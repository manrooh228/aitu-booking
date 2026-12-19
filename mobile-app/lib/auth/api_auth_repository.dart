import 'dart:convert';
import 'dart:io';

import 'auth_repository.dart';

/// API implementation used when AUTH_API_URL is supplied at build time.
/// Tokens live only in memory and are never written to logs or preferences.
class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(String baseUrl) : _base = Uri.parse(baseUrl);
  final Uri _base;
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);
  String? _token;

  Future<Map<String, dynamic>> _request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    try {
      final uri = _base.resolve(path);
      final request = await _client
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 12));
      request.headers.contentType = ContentType.json;
      if (_token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
      }
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      final raw = await utf8.decoder.bind(response).join();
      final decoded = raw.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = decoded['detail'];
        throw AuthException(
          detail is String ? detail : 'Ошибка запроса (${response.statusCode})',
        );
      }
      return decoded;
    } on AuthException {
      rethrow;
    } on SocketException {
      throw const AuthException('Нет соединения с сервером');
    } on HandshakeException {
      throw const AuthException('Не удалось установить защищённое соединение');
    } on FormatException {
      throw const AuthException('Некорректный ответ сервера');
    } on Exception {
      throw const AuthException('Сервер не отвечает. Попробуй ещё раз.');
    }
  }

  AuthUser _acceptSession(Map<String, dynamic> response) {
    final user = response['user'] as Map<String, dynamic>;
    final token = response['access_token'] as String;
    _token = token;
    return AuthUser(
      name: user['name'] as String,
      email: user['email'] as String,
      group: user['group'] as String?,
      studentId: user['student_id'] as String?,
    );
  }

  @override
  Future<AuthUser> login({
    required String email,
    required String password,
  }) async => _acceptSession(
    await _request('POST', 'auth/login', {
      'email': normalizeEmail(email),
      'password': password,
    }),
  );

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await _request('POST', 'auth/register', {
      'name': name.trim(),
      'email': normalizeEmail(email),
      'password': password,
    });
  }

  @override
  Future<AuthUser> verifyEmail({
    required String email,
    required String code,
  }) async => _acceptSession(
    await _request('POST', 'auth/verify-email', {
      'email': normalizeEmail(email),
      'code': code,
    }),
  );

  @override
  Future<void> resendCode({required String email}) async {
    await _request('POST', 'auth/resend-code', {
      'email': normalizeEmail(email),
    });
  }

  @override
  Future<void> logout() async {
    try {
      if (_token != null) await _request('POST', 'auth/logout');
    } finally {
      _token = null;
    }
  }
}
