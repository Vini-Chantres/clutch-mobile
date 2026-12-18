import '../app/format.dart';
import 'api_client.dart';
import 'api_result.dart';

/// `FormerClient`: ex-aluno ou ex-paciente, o vínculo foi encerrado e não voltou.
class FormerClient {
  FormerClient.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String? ?? '',
        email = j['email'] as String? ?? '',
        whatsapp = j['whatsapp'] as String?,
        linkedSince = parseInstant(j['linkedSince']),
        endedAt = parseInstant(j['endedAt']),
        endedByClient = j['endedByClient'] as bool? ?? false;

  final String id, name, email;
  final String? whatsapp;
  final DateTime linkedSince, endedAt;
  final bool endedByClient;
}

/// `FormerClientsApi`: ex-alunos do personal ou ex-pacientes do nutricionista.
class FormerClientsApi {
  FormerClientsApi(this._api);
  final ApiClient _api;

  Future<ApiResult<List<FormerClient>>> list({bool nutritionist = false}) => _api.call(
      'GET', nutritionist ? 'api/nutritionist-patient-links/patients/former' : 'api/trainer/former-students',
      parse: (d) => [for (final r in (d as List? ?? const [])) FormerClient.fromJson(r as Map<String, dynamic>)]);

  /// Convida de volta: vínculo pendente, aviso no sino (site e app) e e-mail.
  Future<ApiResult<bool>> reactivate(String clientId, {bool nutritionist = false}) => _api.callNoContent(
      'POST',
      nutritionist
          ? 'api/nutritionist-patient-links/patients/former/$clientId/reactivate'
          : 'api/trainer/former-students/$clientId/reactivate',
      fallbackError: 'Não foi possível enviar o convite.');
}
