import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:http/http.dart' as http;

import '../api/api_result.dart';
import 'models.dart';

/// Nome do aparelho nas sessões da conta (o `DeviceName` do login).
String deviceName() => Platform.isIOS ? 'iOS' : 'Android';

/// `AuthApi` do APP: endpoints de autenticação num cliente SEM Bearer nem refresh
/// (o refresh não pode recursar). Timeout de 20 s, como o do APP.
class AuthApi {
  AuthApi(this.baseUrl, [http.Client? client]) : _http = client ?? http.Client();

  final Uri baseUrl;
  final http.Client _http;
  static const timeout = Duration(seconds: 20);

  Future<ApiResult<LoginResponse>> login(String email, String password) => _post(
      'api/auth/login',
      {'email': email, 'password': password, 'deviceName': deviceName()},
      'Não foi possível entrar. Tente novamente.',
      LoginResponse.fromJson);

  Future<ApiResult<AuthResponse>> completeTwoFactor(String challenge, String code) => _post(
      'api/auth/login/two-factor',
      {'challenge': challenge, 'code': code, 'deviceName': deviceName()},
      'Não foi possível confirmar o código.',
      AuthResponse.fromJson);

  /// Devolve o e-mail da conta criada (que ainda precisa ser verificado).
  Future<ApiResult<String>> register({
    required String email,
    required String username,
    required String password,
    required String role,
    required String whatsapp,
    String? invitationToken,
    required bool acceptedTerms,
    DateTime? dateOfBirth,
    String? biologicalSex,
  }) =>
      _post(
          'api/auth/register',
          {
            'email': email,
            'username': username,
            'password': password,
            'role': role,
            'whatsapp': whatsapp,
            'invitationToken': invitationToken,
            'acceptedTerms': acceptedTerms,
            'dateOfBirth': dateOfBirth == null ? null : formatDateOnly(dateOfBirth),
            'biologicalSex': biologicalSex,
          },
          'Não foi possível criar a conta. Tente novamente.',
          (j) => j['email'] as String);

  Future<ApiResult<InvitationDetails>> resolveInvitation(String token) => _post(
      'api/invitations/resolve', {'token': token}, 'Convite inválido ou expirado.', InvitationDetails.fromJson);

  Future<ApiResult<AuthResponse>> refresh(String? refreshToken) =>
      _post('api/auth/refresh', {'refreshToken': refreshToken}, 'Sessão expirada.', AuthResponse.fromJson);

  Future<ApiResult<AuthResponse>> verifyEmail(String email, String code) => _post('api/auth/verify-email',
      {'email': email, 'code': code}, 'Não foi possível verificar o e-mail.', AuthResponse.fromJson);

  Future<ApiResult<String>> resendCode(String email) =>
      _post('api/auth/resend-code', {'email': email}, 'Não foi possível reenviar o código.', _message);

  Future<ApiResult<String>> logout(String? refreshToken) =>
      _post('api/auth/logout', {'refreshToken': refreshToken}, 'Não foi possível encerrar a sessão.', _message);

  Future<ApiResult<String>> forgotPassword(String email) =>
      _post('api/auth/forgot-password', {'email': email}, 'Não foi possível solicitar a redefinição.', _message);

  Future<ApiResult<String>> resetPassword(String token, String password, String confirmation) => _post(
      'api/auth/reset-password',
      {'token': token, 'newPassword': password, 'passwordConfirmation': confirmation},
      'Não foi possível redefinir a senha.',
      _message);

  static String _message(Map<String, dynamic> j) => j['message'] as String? ?? '';

  Future<ApiResult<T>> _post<T>(
      String path, Map<String, dynamic> body, String fallbackError, T Function(Map<String, dynamic>) parse) async {
    final http.Response response;
    try {
      response = await _http
          .post(baseUrl.resolve(path), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(timeout);
    } on TimeoutException {
      return const ApiResult.fail('O servidor demorou para responder. Tente novamente.');
    } catch (_) {
      // SocketException, ClientException, HandshakeException: sem conexão útil.
      return const ApiResult.fail('Não foi possível conectar ao servidor. Tente novamente.');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        final data = (jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>)['data'];
        if (data is Map<String, dynamic>) return ApiResult.ok(parse(data));
      } catch (_) {}
      return const ApiResult.fail('Resposta inesperada do servidor.');
    }

    // A API responde falhas de auth/validação como { "error": "..." }.
    return ApiResult.fail(readError(response) ?? fallbackError, statusCode: response.statusCode);
  }
}

/// `{ "error": "..." }` do corpo, ou `null` (403 e 500 não trazem o envelope).
String? readError(http.Response response) {
  try {
    final error = (jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>)['error'];
    return error is String && error.trim().isNotEmpty ? error : null;
  } catch (_) {
    return null;
  }
}
