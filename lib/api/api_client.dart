import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_api.dart';
import '../auth/auth_state.dart';
import 'api_result.dart';

/// Ponte do 402 da API para o shell (`BillingGate` do APP): `subscription_required` leva
/// aos planos; `plan_limit` oferece subir de plano.
class BillingGate {
  static const subscriptionRequired = 'subscription_required';
  static const planLimit = 'plan_limit';

  final _events = StreamController<(String code, String message)>.broadcast();
  Stream<(String code, String message)> get paymentRequired => _events.stream;

  void raise(String code, String message) => _events.add((code, message));
}

/// Idioma do catálogo de exercícios deste aparelho (`ExerciseLanguageStore`), mandado em
/// todo pedido como `Accept-Language`.
class ExerciseLanguage {
  ExerciseLanguage(this._prefs);

  final SharedPreferences _prefs;
  static const fallback = 'pt-BR';
  static const options = [('pt-BR', 'Português (Brasil)'), ('en', 'Inglês')];
  static const _key = 'clutch.exerciseLanguage';

  String get() => normalize(_prefs.getString(_key));

  Future<void> set(String code) => _prefs.setString(_key, normalize(code));

  static String normalize(String? value) =>
      options.map((o) => o.$1).firstWhere((c) => c.toLowerCase() == value?.toLowerCase(), orElse: () => fallback);
}

/// Cliente das APIs autenticadas: o `AuthMessageHandler` + o `ApiCall` do APP.
/// - Bearer e `Accept-Language` em todo pedido;
/// - 401 renova o token UMA vez e repete o pedido. A renovação é serializada: a API
///   rotaciona o refresh token, e dois refresh com o mesmo token derrubariam a família;
/// - 402 avisa o [BillingGate];
/// - respostas no envelope `{ data }` / `{ error }` viram [ApiResult].
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.auth,
    required this.authApi,
    required this.language,
    required this.billing,
    http.Client? client,
  }) : _http = client ?? http.Client();

  final Uri baseUrl;
  final AuthState auth;
  final AuthApi authApi;
  final ExerciseLanguage language;
  final BillingGate billing;
  final http.Client _http;

  /// Timeout padrão do `HttpClient` do .NET, que os clientes do APP não mudam.
  static const timeout = Duration(seconds: 100);

  /// Mensagem de quando a API responde erro sem corpo legível (403 e 500).
  static const defaultError = 'Operação não permitida.';

  Future<(String?, bool)>? _refreshing;

  /// Envia o pedido montado por [build] — chamado de novo no retry, porque um
  /// `BaseRequest` só pode ser enviado uma vez (isso dispensa o buffer do APP).
  Future<http.Response> send(http.BaseRequest Function() build) async {
    final used = auth.accessToken;
    var response = await _send(build(), used);
    if (response.statusCode == 401 && auth.refreshToken != null) {
      final (token, sessionGone) = await _refresh(used);
      if (token == null) {
        // Só a recusa da API encerra a sessão. Sem sinal, API fora ou limite de taxa, o refresh
        // token continua valendo: devolve o 401 e a próxima chamada tenta de novo.
        if (sessionGone) await auth.clear();
      } else {
        response = await _send(build(), token);
      }
    }
    if (response.statusCode == 402) _notifyPaymentRequired(response);
    return response;
  }

  Future<http.Response> _send(http.BaseRequest request, String? token) async {
    request.headers['Accept-Language'] = language.get();
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    return http.Response.fromStream(await _http.send(request).timeout(timeout));
  }

  /// Uma renovação por vez; quem chega durante ela espera o mesmo resultado. Devolve o token
  /// novo, ou nulo e se a API recusou a sessão (400/401) em vez de uma falha passageira.
  Future<(String?, bool)> _refresh(String? used) =>
      _refreshing ??= _doRefresh(used).whenComplete(() => _refreshing = null);

  Future<(String?, bool)> _doRefresh(String? used) async {
    // Outra chamada já renovou depois que esta saiu: reaproveita, sem novo refresh.
    final current = auth.accessToken;
    if (current != null && current != used) return (current, false);
    final result = await authApi.refresh(auth.refreshToken);
    if (!result.isSuccess || result.value == null) {
      return (null, result.statusCode == 400 || result.statusCode == 401);
    }
    await auth.setSession(result.value!);
    return (result.value!.accessToken, false);
  }

  void _notifyPaymentRequired(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final code = body['code'];
      if (code is String) billing.raise(code, body['error'] as String? ?? '');
    } catch (_) {}
  }

  http.Request _request(String method, String path, Object? body, [Map<String, String>? headers]) {
    final r = http.Request(method, baseUrl.resolve(path));
    if (headers != null) r.headers.addAll(headers);
    if (body != null) {
      r.headers['Content-Type'] = 'application/json';
      r.body = jsonEncode(body);
    }
    return r;
  }

  /// `ApiCall.SendAsync`: JSON no envelope `{ data }`. 204 e corpo vazio são sucesso com
  /// valor nulo; [allowNull] aceita `data: null` como sucesso. [headers] entra além do Bearer
  /// (ex.: o `X-Clutch-Retroativa` da avaliação).
  Future<ApiResult<T>> call<T>(
    String method,
    String path, {
    Object? body,
    required T Function(dynamic data) parse,
    String fallbackError = defaultError,
    bool allowNull = false,
    Map<String, String>? headers,
  }) =>
      _guard(() async {
        final response = await send(() => _request(method, path, body, headers));
        if (!_ok(response)) return ApiResult<T>.fail(readError(response) ?? fallbackError);
        if (response.statusCode == 204 || response.bodyBytes.isEmpty) return ApiResult<T>.ok(null);
        try {
          final data = (jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>)['data'];
          if (data != null) return ApiResult<T>.ok(parse(data));
          if (allowNull) return ApiResult<T>.ok(null);
        } catch (_) {
          // JSON ou formato fora do contrato: não derruba a tela.
        }
        return const ApiResult.fail('Resposta inesperada do servidor.');
      });

  /// `ApiCall.SendNoContentAsync`: só importa se deu certo.
  Future<ApiResult<bool>> callNoContent(String method, String path,
          {Object? body, String fallbackError = defaultError}) =>
      _guard(() async {
        final response = await send(() => _request(method, path, body));
        return _ok(response) ? const ApiResult.ok(true) : ApiResult.fail(readError(response) ?? fallbackError);
      });

  static bool _ok(http.Response r) => r.statusCode >= 200 && r.statusCode < 300;

  static Future<ApiResult<T>> _guard<T>(Future<ApiResult<T>> Function() run) async {
    try {
      return await run();
    } on TimeoutException {
      return const ApiResult.fail('O servidor demorou para responder.');
    } on http.ClientException {
      return const ApiResult.fail('Não foi possível conectar ao servidor.');
    } on Exception {
      // SocketException/HandshakeException chegam como exceções de E/S.
      return const ApiResult.fail('Não foi possível conectar ao servidor.');
    }
  }
}
