import '../season/season_models.dart';
import '../training/training_models.dart' show Json;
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

  Future<ApiResult<SeasonInfo>> end(String id) => _api.call('POST', '$_base/$id/end', parse: (d) => SeasonInfo.fromJson(d as Json));
}
