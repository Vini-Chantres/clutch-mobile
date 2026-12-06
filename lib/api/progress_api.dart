import '../training/progress_models.dart';
import '../training/training_models.dart';
import 'api_client.dart';
import 'api_result.dart';
import 'training_api.dart';

/// `ProgressApi.cs`: métricas corporais e check-ins.
class ProgressApi {
  const ProgressApi(this._api);
  final ApiClient _api;

  Future<ApiResult<List<BodyMetric>>> listBodyMetrics({String? studentId, DateTime? from, DateTime? to}) =>
      _api.call('GET', 'api/body-metrics${TrainingApi.periodQuery(studentId, from, to)}',
          parse: (d) => jsonList(d, BodyMetric.fromJson));

  Future<ApiResult<BodyMetric>> createBodyMetric(BodyMetricInput request) =>
      _api.call('POST', 'api/body-metrics', body: request.toJson(), parse: (d) => BodyMetric.fromJson(d as Json));

  Future<ApiResult<BodyMetric>> updateBodyMetric(String id, BodyMetricInput request) => _api.call(
      'PUT', 'api/body-metrics/$id', body: request.toJson(withOwner: false), parse: (d) => BodyMetric.fromJson(d as Json));

  Future<ApiResult<bool>> deleteBodyMetric(String id) => _api.callNoContent('DELETE', 'api/body-metrics/$id');

  Future<ApiResult<List<Checkin>>> listCheckins({String? studentId, DateTime? from, DateTime? to}) =>
      _api.call('GET', 'api/checkins${TrainingApi.periodQuery(studentId, from, to)}', parse: (d) => jsonList(d, Checkin.fromJson));

  Future<ApiResult<Checkin>> createCheckin(CheckinInput request) =>
      _api.call('POST', 'api/checkins', body: request.toJson(), parse: (d) => Checkin.fromJson(d as Json));

  Future<ApiResult<Checkin>> updateCheckin(String id, CheckinInput request) =>
      _api.call('PUT', 'api/checkins/$id', body: request.toJson(withOwner: false), parse: (d) => Checkin.fromJson(d as Json));

  Future<ApiResult<bool>> deleteCheckin(String id) => _api.callNoContent('DELETE', 'api/checkins/$id');
}
