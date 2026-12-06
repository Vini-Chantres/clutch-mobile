import '../nutrition/nutrition_models.dart';
import '../training/training_models.dart' show Json, jsonList;
import 'api_client.dart';
import 'api_result.dart';

/// `decimal.ToString(InvariantCulture)`: "75", "62.5".
String invariantNumber(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// `FoodsApi`: catálogo de alimentos (busca, lote, parecidos) e a parte do admin (F9).
class FoodsApi {
  const FoodsApi(this._api);
  final ApiClient _api;

  Future<ApiResult<FoodPage>> search(String? name, [int page = 1, int pageSize = 20, String? category]) {
    var path = 'api/foods?page=$page&pageSize=$pageSize';
    if (name != null && name.trim().isNotEmpty) path += '&name=${Uri.encodeComponent(name.trim())}';
    if (category != null) path += '&category=${Uri.encodeComponent(category)}';
    return _api.call('GET', path, parse: (d) => FoodPage.fromJson(d as Json));
  }

  Future<ApiResult<List<Food>>> getMany(Iterable<String> ids) async {
    final distinct = ids.toSet();
    if (distinct.isEmpty) return const ApiResult.ok([]);
    final query = distinct.map((id) => 'ids=$id').join('&');
    return _api.call('GET', 'api/foods/batch?$query', parse: (d) => jsonList(d, Food.fromJson));
  }

  Future<ApiResult<Food>> get(String id) => _api.call('GET', 'api/foods/$id', parse: (d) => Food.fromJson(d as Json));

  Future<ApiResult<List<FoodReplacement>>> listReplacements(String id, double grams) => _api.call(
      'GET', 'api/foods/$id/replacements?grams=${invariantNumber(grams)}',
      parse: (d) => jsonList(d, FoodReplacement.fromJson));

  Future<ApiResult<Food>> create(SaveFoodRequest request) =>
      _api.call('POST', 'api/foods', body: request.toJson(), parse: (d) => Food.fromJson((d as Json)['food'] as Json));

  Future<ApiResult<Food>> update(String id, SaveFoodRequest request) =>
      _api.call('PUT', 'api/foods/$id', body: request.toJson(), parse: (d) => Food.fromJson(d as Json));

  Future<ApiResult<bool>> delete(String id) => _api.callNoContent('DELETE', 'api/foods/$id');

  /// Corpo `{ foods: [...] }` do arquivo de importação, como veio.
  Future<ApiResult<FoodImportResult>> import(List<Json> foods) => _api.call('POST', 'api/foods/import',
      body: {'foods': foods}, parse: (d) => FoodImportResult.fromJson(d as Json));
}
