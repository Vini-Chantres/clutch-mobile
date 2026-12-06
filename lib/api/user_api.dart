import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import '../auth/auth_api.dart' show readError;
import '../auth/models.dart';
import 'api_client.dart';
import 'api_result.dart';

/// `ProfessionalProfile`: o perfil pÃºblico do personal/nutricionista no catÃ¡logo.
class ProfessionalProfile {
  const ProfessionalProfile({
    this.city,
    this.state,
    this.description,
    this.publicEmail,
    this.publicWhatsapp,
    required this.published,
  });

  factory ProfessionalProfile.fromJson(Map<String, dynamic> j) => ProfessionalProfile(
        city: j['city'] as String?,
        state: j['state'] as String?,
        description: j['description'] as String?,
        publicEmail: j['publicEmail'] as String?,
        publicWhatsapp: j['publicWhatsapp'] as String?,
        published: j['published'] as bool? ?? false,
      );

  final String? city, state, description, publicEmail, publicWhatsapp;
  final bool published;
}

/// `ReminderPreference`: lembrete de consulta (da conta, nÃ£o do aparelho).
class ReminderPreference {
  const ReminderPreference(this.leadMinutes, this.byEmail);

  factory ReminderPreference.fromJson(Map<String, dynamic> j) =>
      ReminderPreference(j['leadMinutes'] as int?, j['byEmail'] as bool? ?? false);

  final int? leadMinutes;
  final bool byEmail;
}

/// `CalendarFeed`: endereÃ§o do .ics para assinar no Google/Outlook/Apple.
class CalendarFeed {
  const CalendarFeed(this.url, this.webcalUrl);

  factory CalendarFeed.fromJson(Map<String, dynamic> j) =>
      CalendarFeed(j['url'] as String, j['webcalUrl'] as String);

  final String url, webcalUrl;
}

/// `PostalCodeAddress` do ViaCEP.
class PostalCodeAddress {
  const PostalCodeAddress(this.postalCode, this.street, this.neighborhood, this.city, this.state);

  final String postalCode, street, neighborhood, city, state;
}

/// Endpoints da prÃ³pria conta usados em Perfil e ConfiguraÃ§Ãµes: `UserApi` do APP, mais
/// as partes "minhas" de `ProfessionalsApi` (perfil pÃºblico), `ScheduleApi` (lembrete e
/// calendÃ¡rio) e `TrainingApi` (limites dos alertas).
class UserApi {
  UserApi(this._api, {http.Client? viaCep}) : _viaCep = viaCep ?? http.Client();

  final ApiClient _api;
  final http.Client _viaCep;

  static AuthUser _user(dynamic d) => AuthUser.fromJson(d as Map<String, dynamic>);
  static String _message(dynamic d) => (d as Map<String, dynamic>)['message'] as String? ?? '';

  /// `GetMeAsync`: qualquer recusa vira "SessÃ£o invÃ¡lida.", sem ler o corpo.
  Future<ApiResult<AuthUser>> getMe() async {
    try {
      final r = await _api.send(() => http.Request('GET', _api.baseUrl.resolve('api/auth/me')));
      if (r.statusCode < 200 || r.statusCode >= 300) return const ApiResult.fail('SessÃ£o invÃ¡lida.');
      try {
        final data = (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['data'];
        if (data != null) return ApiResult.ok(_user(data));
      } catch (_) {}
      return const ApiResult.fail('Resposta inesperada do servidor.');
    } on TimeoutException {
      return const ApiResult.fail('O servidor demorou para responder.');
    } on Exception {
      return const ApiResult.fail('NÃ£o foi possÃ­vel conectar ao servidor.');
    }
  }

  Future<ApiResult<AuthUser>> updateProfile({
    String? biologicalSex,
    DateTime? dateOfBirth,
    String? whatsapp,
    String? username,
    String? socialLinks,
    num? height,
  }) =>
      _api.call('PUT', 'api/auth/me/profile',
          body: {
            'biologicalSex': biologicalSex,
            'dateOfBirth': dateOfBirth == null ? null : formatDateOnly(dateOfBirth),
            'whatsapp': whatsapp,
            'username': username,
            'socialLinks': socialLinks,
            'height': height,
          },
          parse: _user,
          fallbackError: 'NÃ£o foi possÃ­vel salvar.');

  Future<ApiResult<AuthUser>> updateAddress(UserAddress a) => _api.call('PUT', 'api/auth/me/address',
      body: a.toJson(), parse: _user, fallbackError: 'NÃ£o foi possÃ­vel salvar o endereÃ§o.');

  Future<ApiResult<AuthUser>> removeAddress() =>
      _api.call('DELETE', 'api/auth/me/address', parse: _user, fallbackError: 'NÃ£o foi possÃ­vel remover o endereÃ§o.');

  /// Envia a foto ORIGINAL (multipart, campo "file"); a API orienta, reduz e recodifica.
  Future<ApiResult<AuthUser>> updatePhoto(Uint8List bytes, String contentType, String fileName) async {
    try {
      final r = await _api.send(() => http.MultipartRequest('POST', _api.baseUrl.resolve('api/auth/me/photo'))
        ..files.add(http.MultipartFile.fromBytes('file', bytes,
            filename: fileName, contentType: MediaType.parse(contentType))));
      if (r.statusCode < 200 || r.statusCode >= 300) {
        return ApiResult.fail(readError(r) ?? 'NÃ£o foi possÃ­vel enviar a foto.');
      }
      try {
        final data = (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['data'];
        if (data != null) return ApiResult.ok(_user(data));
      } catch (_) {}
      return const ApiResult.fail('Resposta inesperada do servidor.');
    } on TimeoutException {
      return const ApiResult.fail('O servidor demorou para responder.');
    } on Exception {
      return const ApiResult.fail('NÃ£o foi possÃ­vel conectar ao servidor.');
    }
  }

  Future<ApiResult<AuthUser>> removePhoto() =>
      _api.call('DELETE', 'api/auth/me/photo', parse: _user, fallbackError: 'NÃ£o foi possÃ­vel remover a foto.');

  Future<ApiResult<String>> changePassword(String current, String next, String confirmation) =>
      _api.call('POST', 'api/auth/change-password',
          body: {'currentPassword': current, 'newPassword': next, 'passwordConfirmation': confirmation},
          parse: _message,
          fallbackError: 'NÃ£o foi possÃ­vel alterar a senha.');

  Future<ApiResult<String>> logoutAll() => _api.call('POST', 'api/auth/logout-all',
      body: const <String, dynamic>{}, parse: _message, fallbackError: 'NÃ£o foi possÃ­vel encerrar as sessÃµes.');

  Future<ApiResult<String>> deleteAccount(String password) => _api.call('POST', 'api/auth/me/delete',
      body: {'password': password}, parse: _message, fallbackError: 'NÃ£o foi possÃ­vel excluir a conta.');

  /// Os dados da conta num JSON (LGPD). Qualquer falha vira a mesma mensagem.
  Future<ApiResult<Uint8List>> exportMyData() async {
    const error = 'NÃ£o foi possÃ­vel baixar seus dados.';
    try {
      final r = await _api.send(() => http.Request('GET', _api.baseUrl.resolve('api/auth/me/export')));
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? error);
      return ApiResult.ok(r.bodyBytes);
    } catch (_) {
      return const ApiResult.fail(error);
    }
  }

  // --- Perfil pÃºblico (ProfessionalsApi) ---

  static ProfessionalProfile _pro(dynamic d) => ProfessionalProfile.fromJson(d as Map<String, dynamic>);

  Future<ApiResult<ProfessionalProfile>> getMyProfessionalProfile() => _api.call('GET', 'api/professionals/me',
      parse: _pro, fallbackError: 'NÃ£o foi possÃ­vel carregar o perfil profissional.');

  Future<ApiResult<ProfessionalProfile>> updateMyProfessionalProfile(ProfessionalProfile p) =>
      _api.call('PUT', 'api/professionals/me',
          body: {
            'city': p.city,
            'state': p.state,
            'description': p.description,
            'publicEmail': p.publicEmail,
            'publicWhatsapp': p.publicWhatsapp,
            'published': p.published,
          },
          parse: _pro,
          fallbackError: 'NÃ£o foi possÃ­vel salvar o perfil profissional.');

  // --- Lembrete e calendÃ¡rio (ScheduleApi) ---

  static ReminderPreference _reminder(dynamic d) => ReminderPreference.fromJson(d as Map<String, dynamic>);
  static CalendarFeed _feed(dynamic d) => CalendarFeed.fromJson(d as Map<String, dynamic>);

  Future<ApiResult<ReminderPreference>> getReminder() => _api.call('GET', 'api/agenda/lembrete', parse: _reminder);

  Future<ApiResult<ReminderPreference>> setReminder(int? leadMinutes, bool byEmail) => _api.call(
      'PUT', 'api/agenda/lembrete',
      body: {'leadMinutes': leadMinutes, 'byEmail': byEmail}, parse: _reminder);

  Future<ApiResult<CalendarFeed>> getCalendarFeed() => _api.call('GET', 'api/agenda/calendario', parse: _feed);

  Future<ApiResult<CalendarFeed>> rotateCalendarFeed() =>
      _api.call('POST', 'api/agenda/calendario/rotacionar', parse: _feed);

  // --- PreferÃªncias do profissional (TrainingApi) ---
  // Mapa cru: a tela sÃ³ mexe nos limites dos alertas e devolve o resto como veio
  // (o `_prefs with { ... }` do APP), sem modelar o "Meu padrÃ£o" do editor de treino.

  Future<ApiResult<Map<String, dynamic>>> getProfessionalPreferences() =>
      _api.call('GET', 'api/professional-preferences', parse: (d) => Map<String, dynamic>.from(d as Map));

  Future<ApiResult<Map<String, dynamic>>> saveProfessionalPreferences(Map<String, dynamic> prefs) =>
      _api.call('PUT', 'api/professional-preferences', body: prefs, parse: (d) => Map<String, dynamic>.from(d as Map));

  // --- ViaCEP (`ViaCepClient`, timeout de 8 s) ---

  Future<ApiResult<PostalCodeAddress>> findPostalCode(String postalCode) async {
    final digits = postalCode.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 8) return const ApiResult.fail('Informe um CEP com 8 dÃ­gitos.');
    try {
      final r = await _viaCep
          .get(Uri.parse('https://viacep.com.br/ws/$digits/json/'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode < 200 || r.statusCode >= 300) return const ApiResult.fail('NÃ£o foi possÃ­vel consultar o CEP.');
      final Map<String, dynamic> j;
      try {
        j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {
        return const ApiResult.fail('Resposta inesperada ao consultar o CEP.');
      }
      if ('${j['erro']}'.toLowerCase() == 'true') return const ApiResult.fail('CEP nÃ£o encontrado.');
      return ApiResult.ok(PostalCodeAddress(digits, j['logradouro'] as String? ?? '', j['bairro'] as String? ?? '',
          j['localidade'] as String? ?? '', j['uf'] as String? ?? ''));
    } on TimeoutException {
      return const ApiResult.fail('A consulta do CEP demorou para responder. Preencha o endereÃ§o manualmente.');
    } on Exception {
      return const ApiResult.fail('NÃ£o foi possÃ­vel consultar o CEP. Preencha o endereÃ§o manualmente.');
    }
  }
}
