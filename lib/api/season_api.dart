import '../season/season_models.dart';
import '../season/season_progress_models.dart';
import '../season/season_training_models.dart';
import '../training/training_models.dart' show Json, jsonList;
import 'api_client.dart';
import 'api_result.dart';

/// `SeasonApi`: a temporada do aluno (/api/seasons).
class SeasonApi {
  const SeasonApi(this._api);
  final ApiClient _api;

  static const _base = 'api/seasons';

  Future<ApiResult<SeasonCatalog>> catalog() => _api.call('GET', '$_base/catalog', parse: (d) => SeasonCatalog.fromJson(d as Json));

  Future<ApiResult<SeasonCurrent>> current(String? ownerId) => _api.call('GET',
      '$_base/current${ownerId == null ? '' : '?ownerId=$ownerId'}', parse: (d) => SeasonCurrent.fromJson(d as Json));

  Future<ApiResult<SeasonPlan>> preview(String ownerId, SeasonDraft draft) => _api.call('POST', '$_base/preview',
      body: {'ownerId': ownerId, 'season': draft.toJson()}, parse: (d) => SeasonPlan.fromJson(d as Json));

  Future<ApiResult<SeasonInfo>> create(String ownerId, SeasonDraft draft) => _api.call('POST', _base,
      body: {'ownerId': ownerId, 'season': draft.toJson()}, parse: (d) => SeasonInfo.fromJson(d as Json));

  Future<ApiResult<SeasonInfo>> update(String id, int version, SeasonDraft draft) => _api.call('PUT', '$_base/$id',
      body: {'version': version, 'season': draft.toJson()}, parse: (d) => SeasonInfo.fromJson(d as Json));

  // ── Fase 2: treinos ──

  Future<ApiResult<SeasonTrainingOverview>> trainings(String id) =>
      _api.call('GET', '$_base/$id/trainings', parse: (d) => SeasonTrainingOverview.fromJson(d as Json));

  Future<ApiResult<SeasonTrainingWeek>> week(String id, int week) =>
      _api.call('GET', '$_base/$id/trainings/weeks/$week', parse: (d) => SeasonTrainingWeek.fromJson(d as Json));

  Future<ApiResult<SeasonTrainingOverview>> apply(String id) =>
      _api.call('POST', '$_base/$id/trainings', parse: (d) => SeasonTrainingOverview.fromJson(d as Json));

  Future<ApiResult<SeasonTrainingOverview>> approvalMode(String id, String mode) => _api.call('PUT', '$_base/$id/trainings/approval',
      body: {'mode': mode}, parse: (d) => SeasonTrainingOverview.fromJson(d as Json));

  /// action: save, approve ou skip. day 0 = segunda da semana da sessão; 7–13 = semana seguinte.
  Future<ApiResult<SeasonTrainingWeek>> saveSession(String id, Json request) =>
      _api.call('PUT', '$_base/$id/trainings/sessions', body: request, parse: (d) => SeasonTrainingWeek.fromJson(d as Json));

  Future<ApiResult<SeasonTrainingWeek>> resetSession(String id, String key) => _api.call('POST', '$_base/$id/trainings/sessions/reset',
      body: {'key': key}, parse: (d) => SeasonTrainingWeek.fromJson(d as Json));

  Future<ApiResult<SeasonTrainingWeek>> approveWeek(String id, int week) =>
      _api.call('POST', '$_base/$id/trainings/weeks/$week/approve', parse: (d) => SeasonTrainingWeek.fromJson(d as Json));

  Future<ApiResult<SeasonTrainingWeek>> regenerateWeek(String id, int week) =>
      _api.call('POST', '$_base/$id/trainings/weeks/$week/regenerate', parse: (d) => SeasonTrainingWeek.fromJson(d as Json));

  /// "Copiar esta semana para…": scope = next, phase ou weeks (com [weeks]).
  Future<ApiResult<SeasonTrainingWeek>> copyWeek(String id, int week, String scope, [List<int>? weeks]) =>
      _api.call('POST', '$_base/$id/trainings/weeks/$week/copy',
          body: {'scope': scope, 'weeks': weeks}, parse: (d) => SeasonTrainingWeek.fromJson(d as Json));

  Future<ApiResult<SeasonTrainingOverview>> decidePreviousPlan(String id, bool archive) =>
      _api.call('PUT', '$_base/$id/trainings/previous-plan',
          body: {'archive': archive}, parse: (d) => SeasonTrainingOverview.fromJson(d as Json));

  Future<ApiResult<List<SeasonExerciseOption>>> exerciseOptions(String pattern, [String? exerciseId]) => _api.call('GET',
      '$_base/exercise-options?pattern=${Uri.encodeQueryComponent(pattern)}${exerciseId == null ? '' : '&exerciseId=$exerciseId'}',
      parse: (d) => jsonList(d, SeasonExerciseOption.fromJson));

  /// Planos do aluno e modelos que podem ser a base da musculação.
  Future<ApiResult<List<SeasonBaseOption>>> baseOptions(String ownerId) =>
      _api.call('GET', '$_base/base-options?ownerId=$ownerId', parse: (d) => jsonList(d, SeasonBaseOption.fromJson));

  Future<ApiResult<SeasonBaseReview>> baseReview(String ownerId, String? planId) => _api.call('GET',
      '$_base/base-review?ownerId=$ownerId${planId == null ? '' : '&planId=$planId'}',
      parse: (d) => SeasonBaseReview.fromJson(d as Json));

  Future<ApiResult<SeasonProgress>> progress(String id) =>
      _api.call('GET', '$_base/$id/progress', parse: (d) => SeasonProgress.fromJson(d as Json));

  Future<ApiResult<SeasonProgress>> decideLightWeek(String id, int week, bool accept) => _api.call('POST', '$_base/$id/light-weeks',
      body: {'week': week, 'accept': accept}, parse: (d) => SeasonProgress.fromJson(d as Json));

  Future<ApiResult<SeasonInfo>> end(String id) => _api.call('POST', '$_base/$id/end', parse: (d) => SeasonInfo.fromJson(d as Json));
}
