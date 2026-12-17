import '../nutrition/nutrition_models.dart';
import '../training/training_models.dart' show Json, jsonList;
import 'api_client.dart';
import 'api_result.dart';

/// `DietTemplatesApi`: modelos de dieta do profissional.
class DietTemplatesApi {
  const DietTemplatesApi(this._api);
  final ApiClient _api;

  static DietTemplate _template(dynamic d) => DietTemplate.fromJson(d as Json);

  Future<ApiResult<List<DietTemplateSummary>>> list() =>
      _api.call('GET', 'api/diet-templates', parse: (d) => jsonList(d, DietTemplateSummary.fromJson));

  Future<ApiResult<DietTemplate>> get(String id) => _api.call('GET', 'api/diet-templates/$id', parse: _template);

  Future<ApiResult<DietTemplate>> create(SaveDietTemplateRequest request) =>
      _api.call('POST', 'api/diet-templates', body: request.toJson(), parse: _template);

  /// Edita com [SaveDietTemplateRequest.expectedVersion].
  Future<ApiResult<DietTemplate>> update(String id, SaveDietTemplateRequest request) =>
      _api.call('PUT', 'api/diet-templates/$id', body: request.toJson(), parse: _template);

  Future<ApiResult<bool>> deactivate(String id) => _api.callNoContent('POST', 'api/diet-templates/$id/deactivate');
}
