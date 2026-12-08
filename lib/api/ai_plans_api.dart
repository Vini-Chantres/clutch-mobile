import '../ai_plan/ai_plan_models.dart';
import 'api_client.dart';
import 'api_result.dart';

/// `AiPlansApi.cs`: cliente de `/api/ai-plans`.
class AiPlansApi {
  const AiPlansApi(this._api);
  final ApiClient _api;
  static const _base = 'api/ai-plans';

  static AiPlanDraft _draft(dynamic d) => AiPlanDraft.fromJson(d as Map<String, dynamic>);
  static AiPlanRequestSummary _summary(dynamic d) => AiPlanRequestSummary.fromJson(d as Map<String, dynamic>);
  static List<AiPlanRequestSummary> _list(dynamic d) => [for (final x in d as List) _summary(x)];

  Future<ApiResult<AiPlanDraft>> getCurrent() => _api.call('GET', '$_base/current', parse: _draft);

  Future<ApiResult<AiPlanDraft>> saveCurrent(AiPlanAnswers answers) =>
      _api.call('PUT', '$_base/current', body: {'answers': answers.toJson()}, parse: _draft);

  Future<ApiResult<AiPlanRequestSummary>> submit(String consentVersion) => _api.call('POST', '$_base/current/submit',
      body: {'consent': true, 'consentVersion': consentVersion}, parse: _summary);

  Future<ApiResult<List<AiPlanRequestSummary>>> list() => _api.call('GET', _base, parse: _list);

  Future<ApiResult<AiPlanRequestSummary>> get(String id) => _api.call('GET', '$_base/$id', parse: _summary);

  /// Pedidos de um aluno, para ele ou para o personal/nutricionista vinculado.
  Future<ApiResult<List<AiPlanRequestSummary>>> listForStudent(String studentId) =>
      _api.call('GET', '$_base/students/$studentId', parse: _list);
}
