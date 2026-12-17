import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../auth/auth_api.dart' show readError;
import '../auth/models.dart' show formatDateOnly;
import '../endurance/endurance_models.dart';
import '../training/training_models.dart' show Json, jsonList;
import 'api_client.dart';
import 'api_result.dart';

/// `EnduranceApi`: cliente de /api/endurance e dos relógios (api/integrations).
class EnduranceApi {
  const EnduranceApi(this._api);
  final ApiClient _api;

  static const _base = 'api/endurance';

  static String _owner(String? ownerId, String separator) => ownerId == null ? '' : '${separator}ownerId=$ownerId';

  Future<ApiResult<T>> _get<T>(String path, T Function(Json) f) => _api.call('GET', path, parse: (d) => f(d as Json));

  Future<ApiResult<T>> _send<T>(String method, String path, Object? body, T Function(Json) f) =>
      _api.call(method, path, body: body, parse: (d) => f(d as Json));

  Future<ApiResult<ScheduledWorkout>> _workout(String method, String path, [Object? body]) =>
      _send(method, path, body, ScheduledWorkout.fromJson);

  // ── Calendário e treinos planejados ──

  Future<ApiResult<EnduranceCalendar>> getCalendar(String? ownerId, DateTime from, DateTime to) => _get(
      '$_base/calendar?from=${formatDateOnly(from)}&to=${formatDateOnly(to)}${_owner(ownerId, '&')}', EnduranceCalendar.fromJson);

  Future<ApiResult<ScheduledWorkout>> getScheduled(String id) => _workout('GET', '$_base/scheduled/$id');

  Future<ApiResult<ScheduledWorkout>> createScheduled(CreateScheduledWorkoutRequest request) =>
      _workout('POST', '$_base/scheduled', request.toJson());

  Future<ApiResult<ScheduledWorkout>> updateScheduled(String id, UpdateScheduledWorkoutRequest request) =>
      _workout('PUT', '$_base/scheduled/$id', request.toJson());

  Future<ApiResult<ScheduledWorkout>> moveScheduled(String id, DateTime date) =>
      _workout('POST', '$_base/scheduled/$id/move', {'date': formatDateOnly(date)});

  Future<ApiResult<List<ScheduledWorkout>>> copyScheduled(String id, List<DateTime> dates) => _api.call('POST',
      '$_base/scheduled/$id/copy', body: {'dates': dates.map(formatDateOnly).toList()}, parse: (d) => jsonList(d, ScheduledWorkout.fromJson));

  Future<ApiResult<ScheduledWorkout>> skipScheduled(String id, String? reason) =>
      _workout('POST', '$_base/scheduled/$id/skip', {'reason': reason});

  Future<ApiResult<ScheduledWorkout>> unskipScheduled(String id) => _workout('POST', '$_base/scheduled/$id/unskip');

  Future<ApiResult<bool>> deleteScheduled(String id) => _api.callNoContent('DELETE', '$_base/scheduled/$id');

  /// [op]: copy | move | delete sobre [from, to]; copy/move levam para [target] + (data − from).
  Future<ApiResult<EnduranceBulkResult>> bulk(String? ownerId, String op, DateTime from, DateTime to, DateTime? target) =>
      _send('POST', '$_base/calendar/bulk', {
        'ownerId': ownerId,
        'op': op,
        'from': formatDateOnly(from),
        'to': formatDateOnly(to),
        'target': dateOnlyOrNull(target),
      }, EnduranceBulkResult.fromJson);

  Future<ApiResult<EnduranceStructurePreview>> previewStructure(String? ownerId, DateTime? date, EnduranceWorkoutStructure structure) =>
      _send('POST', '$_base/structure/preview', {'ownerId': ownerId, 'date': dateOnlyOrNull(date), 'structure': structure.toJson()},
          EnduranceStructurePreview.fromJson);

  Future<ApiResult<ScheduledWorkout>> linkActivity(String scheduledId, String activityId) =>
      _workout('POST', '$_base/scheduled/$scheduledId/link', {'activityId': activityId});

  Future<ApiResult<ScheduledWorkout>> unlinkActivity(String scheduledId) => _workout('DELETE', '$_base/scheduled/$scheduledId/link');

  Future<ApiResult<ScheduledWorkout>> sendToWatch(String id) => _workout('POST', '$_base/scheduled/$id/send');

  // ── Biblioteca ──

  Future<ApiResult<EnduranceTemplatePage>> listTemplates(String? sport, String? search, {int page = 1, int pageSize = 50}) => _get(
      '$_base/templates?page=$page&pageSize=$pageSize'
      '${sport == null || sport.trim().isEmpty ? '' : '&sport=$sport'}'
      '${search == null || search.trim().isEmpty ? '' : '&q=${Uri.encodeComponent(search)}'}',
      EnduranceTemplatePage.fromJson);

  Future<ApiResult<EnduranceTemplate>> getTemplate(String id) => _get('$_base/templates/$id', EnduranceTemplate.fromJson);

  Future<ApiResult<EnduranceTemplate>> createTemplate(SaveEnduranceTemplateRequest request) =>
      _send('POST', '$_base/templates', request.toJson(), EnduranceTemplate.fromJson);

  Future<ApiResult<EnduranceTemplate>> updateTemplate(String id, SaveEnduranceTemplateRequest request) =>
      _send('PUT', '$_base/templates/$id', request.toJson(), EnduranceTemplate.fromJson);

  Future<ApiResult<bool>> archiveTemplate(String id) => _api.callNoContent('POST', '$_base/templates/$id/archive');

  Future<ApiResult<EnduranceTemplate>> duplicateTemplate(String id) =>
      _send('POST', '$_base/templates/$id/duplicate', null, EnduranceTemplate.fromJson);

  // ── Limiares ──

  Future<ApiResult<List<EnduranceThresholds>>> listThresholds(String? ownerId) => _api.call(
      'GET', '$_base/thresholds${_owner(ownerId, '?')}', parse: (d) => jsonList(d, EnduranceThresholds.fromJson));

  Future<ApiResult<List<EnduranceThresholds>>> currentThresholds(String? ownerId) => _api.call(
      'GET', '$_base/thresholds/current${_owner(ownerId, '?')}', parse: (d) => jsonList(d, EnduranceThresholds.fromJson));

  Future<ApiResult<EnduranceThresholds>> createThresholds(CreateEnduranceThresholdsRequest request) =>
      _send('POST', '$_base/thresholds', request.toJson(), EnduranceThresholds.fromJson);

  Future<ApiResult<bool>> deleteThresholds(String id) => _api.callNoContent('DELETE', '$_base/thresholds/$id');

  // ── Atividades ──

  Future<ApiResult<EnduranceActivityPage>> listActivities(String? ownerId, String? sport, String? cursor, {int pageSize = 30}) => _get(
      '$_base/activities?pageSize=$pageSize${_owner(ownerId, '&')}'
      '${sport == null || sport.trim().isEmpty ? '' : '&sport=$sport'}'
      '${cursor == null ? '' : '&cursor=${Uri.encodeComponent(cursor)}'}',
      EnduranceActivityPage.fromJson);

  Future<ApiResult<EnduranceActivityDetail>> getActivity(String id) =>
      _get('$_base/activities/$id', EnduranceActivityDetail.fromJson);

  /// As séries vêm cruas (JSON guardado), sem o envelope `{ data }`.
  Future<ApiResult<EnduranceStreams>> getStreams(String id) async {
    try {
      final r = await _api.send(() => http.Request('GET', _api.baseUrl.resolve('$_base/activities/$id/streams')));
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? ApiClient.defaultError);
      final json = jsonDecode(utf8.decode(r.bodyBytes));
      if (json is! Json) return const ApiResult.fail('Séries indisponíveis.');
      return ApiResult.ok(EnduranceStreams.fromJson(json));
    } on Exception {
      return const ApiResult.fail('Não foi possível carregar o gráfico.');
    } on TypeError {
      return const ApiResult.fail('Não foi possível carregar o gráfico.');
    }
  }

  Future<ApiResult<EnduranceActivityDetail>> updateActivity(String id, UpdateEnduranceActivityRequest request) =>
      _send('PATCH', '$_base/activities/$id', request.toJson(), EnduranceActivityDetail.fromJson);

  Future<ApiResult<bool>> deleteActivity(String id) => _api.callNoContent('DELETE', '$_base/activities/$id');

  /// Arquivo FIT (até 25 MB) no campo `file`, como `application/octet-stream`.
  Future<ApiResult<EnduranceUploadResult>> uploadActivity(String? ownerId, String fileName, Uint8List content) async {
    try {
      final r = await _api.send(() => http.MultipartRequest('POST', _api.baseUrl.resolve('$_base/activities/upload${_owner(ownerId, '?')}'))
        ..files.add(http.MultipartFile.fromBytes('file', content, filename: fileName, contentType: MediaType('application', 'octet-stream'))));
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? ApiClient.defaultError);
      final data = (jsonDecode(utf8.decode(r.bodyBytes)) as Json)['data'];
      if (data is Json) return ApiResult.ok(EnduranceUploadResult.fromJson(data));
      return const ApiResult.fail('Resposta inesperada do servidor.');
    } on TimeoutException {
      return const ApiResult.fail('O servidor demorou para responder.');
    } on Exception {
      return const ApiResult.fail('Não foi possível conectar ao servidor.');
    }
  }

  Future<ApiResult<EnduranceUploadResult>> recordActivity(RecordEnduranceActivityRequest request) =>
      _send('POST', '$_base/activities/recorded', request.toJson(), EnduranceUploadResult.fromJson);

  /// Treino do Health Connect / Apple Saúde; o mesmo registro de novo volta como `duplicate`.
  Future<ApiResult<EnduranceUploadResult>> importActivity(ImportEnduranceActivityRequest request) =>
      _send('POST', '$_base/activities/import', request.toJson(), EnduranceUploadResult.fromJson);

  /// URL assinada do arquivo original.
  Future<ApiResult<String>> getRawFileUrl(String id) =>
      _api.call('GET', '$_base/activities/$id/raw', parse: (d) => d as String);

  // ── Relógios (api/integrations) e inbox do admin ──

  Future<ApiResult<List<DeviceProviderInfo>>> listDeviceProviders() =>
      _api.call('GET', 'api/integrations/providers', parse: (d) => jsonList(d, DeviceProviderInfo.fromJson));

  Future<ApiResult<List<DeviceConnectionInfo>>> listDeviceConnections(String? ownerId) => _api.call(
      'GET', 'api/integrations/connections${_owner(ownerId, '?')}', parse: (d) => jsonList(d, DeviceConnectionInfo.fromJson));

  Future<ApiResult<DeviceConnectStart>> connectDevice(String provider, String consentVersion) => _send('POST',
      'api/integrations/$provider/connect', {'acceptConsent': true, 'consentVersion': consentVersion}, DeviceConnectStart.fromJson);

  Future<ApiResult<DeviceConnectionInfo>> completeDeviceConnection(String provider, String ticket) =>
      _send('POST', 'api/integrations/$provider/complete', {'ticket': ticket}, DeviceConnectionInfo.fromJson);

  Future<ApiResult<DeviceConnectionInfo>> updateDeviceConnection(String id, {bool? receiveActivities, bool? sendWorkouts}) => _send(
      'PATCH', 'api/integrations/connections/$id', {'receiveActivities': receiveActivities, 'sendWorkouts': sendWorkouts},
      DeviceConnectionInfo.fromJson);

  Future<ApiResult<bool>> backfillDevice(String id, int days) =>
      _api.callNoContent('POST', 'api/integrations/connections/$id/backfill', body: {'days': days});

  Future<ApiResult<bool>> disconnectDevice(String id, bool deleteImportedData) => _api.callNoContent(
      'DELETE', 'api/integrations/connections/$id?deleteImportedData=${deleteImportedData ? 'true' : 'false'}');

  Future<ApiResult<DeviceInboxPage>> listDeviceInbox(String? status, int page) => _get(
      'api/admin/endurance/inbox?page=$page${status == null || status.isEmpty ? '' : '&status=$status'}', DeviceInboxPage.fromJson);

  Future<ApiResult<bool>> retryDeviceInboxEvent(String id) => _api.callNoContent('POST', 'api/admin/endurance/inbox/$id/retry');
}
