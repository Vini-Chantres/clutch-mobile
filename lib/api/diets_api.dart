import '../auth/models.dart' show formatDateOnly;
import '../nutrition/nutrition_models.dart';
import '../training/training_models.dart' show Json, jsonList;
import 'api_client.dart';
import 'api_result.dart';

/// `DietsApi`: dieta atual, edição, histórico e registro das refeições.
class DietsApi {
  const DietsApi(this._api);
  final ApiClient _api;

  static Diet _diet(dynamic d) => Diet.fromJson(d as Json);

  Future<ApiResult<Diet>> getCurrent([String? ownerId]) => _api.call(
      'GET', ownerId == null ? 'api/diets/current' : 'api/diets/current?ownerId=$ownerId',
      parse: _diet);

  /// Cria com [SaveDietRequest.ownerId].
  Future<ApiResult<Diet>> create(SaveDietRequest request) =>
      _api.call('POST', 'api/diets', body: request.toJson(), parse: _diet);

  /// Edita com [SaveDietRequest.expectedVersion].
  Future<ApiResult<Diet>> update(String dietId, SaveDietRequest request) =>
      _api.call('PUT', 'api/diets/$dietId', body: request.toJson(), parse: _diet);

  Future<ApiResult<DietHistoryPage>> listHistory(String dietId, [int page = 1, int pageSize = 20]) => _api.call(
      'GET', 'api/diets/$dietId/history?page=$page&pageSize=$pageSize',
      parse: (d) => DietHistoryPage.fromJson(d as Json));

  Future<ApiResult<DietRevision>> getRevision(String dietId, String revisionId) => _api.call(
      'GET', 'api/diets/$dietId/history/$revisionId',
      parse: (d) => DietRevision.fromJson(d as Json));

  Future<ApiResult<RegisterMealLogResult>> registerMeal(String dietId, RegisterMealLogRequest request) => _api.call(
      'POST', 'api/diets/$dietId/logs',
      body: request.toJson(), parse: (d) => RegisterMealLogResult.fromJson(d as Json));

  Future<ApiResult<List<MealLog>>> listLogs(DateTime from, DateTime to, [String? ownerId]) => _api.call('GET',
      'api/diets/logs?from=${formatDateOnly(from)}&to=${formatDateOnly(to)}${ownerId == null ? '' : '&ownerId=$ownerId'}',
      parse: (d) => jsonList(d, MealLog.fromJson));

  Future<ApiResult<bool>> deleteLog(String dietId, DateTime date, int mealSortOrder) => _api.callNoContent(
      'DELETE', 'api/diets/$dietId/logs?date=${formatDateOnly(date)}&mealSortOrder=$mealSortOrder');

  Future<ApiResult<bool>> requestAdjustment(String dietId, String? message) =>
      _api.callNoContent('POST', 'api/diets/$dietId/adjustment-request', body: {'message': message});
}
