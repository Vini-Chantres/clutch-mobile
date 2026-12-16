import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import '../auth/auth_api.dart' show readError;
import '../auth/models.dart' show formatDateOnly;
import '../training/achievement_models.dart';
import '../training/library_models.dart';
import '../training/plan_editing.dart';
import '../training/training_models.dart';
import 'api_client.dart';
import 'api_result.dart';

/// Arquivo de mídia para enviar (`ExerciseMediaUpload`).
class MediaUpload {
  const MediaUpload(this.bytes, this.fileName, this.contentType);
  final Uint8List bytes;
  final String fileName, contentType;
}

/// `TrainingApi.cs`: catálogo, planos, sessões, biblioteca e conquistas. O dashboard fica
/// no `DashboardApi` (F2). Todas as falhas sem mensagem da API saem como
/// `ApiClient.defaultError`, igual ao `ApiCall.DefaultError` do APP.
class TrainingApi {
  const TrainingApi(this._api);
  final ApiClient _api;

  Future<ApiResult<T>> _get<T>(String path, T Function(dynamic) parse) => _api.call('GET', path, parse: parse);

  Future<ApiResult<T>> _send<T>(String method, String path, Object? body, T Function(dynamic) parse) =>
      _api.call(method, path, body: body, parse: parse);

  static Exercise _exercise(dynamic d) => Exercise.fromJson(d as Json);
  static WorkoutPlan _plan(dynamic d) => WorkoutPlan.fromJson(d as Json);
  static List<WorkoutPlanSummary> _summaries(dynamic d) => jsonList(d, WorkoutPlanSummary.fromJson);
  static List<VolumeGoal> _goals(dynamic d) => jsonList(d, VolumeGoal.fromJson);

  /// "?studentId=…&from=…&to=…" só com o que veio; datas no formato da API.
  static String periodQuery(String? studentId, DateTime? from, DateTime? to) {
    final query = [
      if (studentId != null) 'studentId=$studentId',
      if (from != null) 'from=${formatDateOnly(from)}',
      if (to != null) 'to=${formatDateOnly(to)}',
    ];
    return query.isEmpty ? '' : '?${query.join('&')}';
  }

  // --- Catálogo ---

  Future<ApiResult<List<Exercise>>> listExercises([String? muscleGroup]) => _get(
      muscleGroup == null || muscleGroup.trim().isEmpty
          ? 'api/exercises'
          : 'api/exercises?muscleGroup=${Uri.encodeComponent(muscleGroup)}',
      (d) => jsonList(d, Exercise.fromJson));

  Future<ApiResult<Exercise>> getExerciseMedia(String id) => _get('api/exercises/$id/media', _exercise);

  Future<ApiResult<Exercise>> createExercise(ExerciseInput input) => _send('POST', 'api/exercises', input.toJson(), _exercise);

  Future<ApiResult<Exercise>> updateExercise(String id, ExerciseInput input) =>
      _send('PUT', 'api/exercises/$id', input.toJson(), _exercise);

  Future<ApiResult<bool>> deleteExercise(String id) => _api.callNoContent('DELETE', 'api/exercises/$id');

  Future<ApiResult<Exercise>> uploadExerciseMedia(String id, {MediaUpload? image, MediaUpload? video}) =>
      _multipart('api/exercises/$id/media', {'image': ?image, 'video': ?video}, _exercise);

  Future<ApiResult<Exercise>> uploadPersonalExerciseVideo(String id, MediaUpload video) =>
      _multipart('api/exercises/$id/personal-video', {'video': video}, _exercise);

  Future<ApiResult<Exercise>> setPersonalExerciseYoutubeVideo(String id, String url) =>
      _send('PUT', 'api/exercises/$id/personal-video/youtube', {'url': url}, _exercise);

  Future<ApiResult<Exercise>> deletePersonalExerciseVideo(String id) =>
      _send('DELETE', 'api/exercises/$id/personal-video', null, _exercise);

  Future<ApiResult<ExerciseImportResult>> importExerciseFile(MediaUpload file, {bool substituir = false}) => _multipart(
      'api/exercises/importar/arquivo?substituir=$substituir', {'arquivo': file}, (d) => ExerciseImportResult.fromJson(d as Json));

  Future<ApiResult<ExerciseImportResult>> importExercises(List<ExerciseInput> inputs) => _send('POST', 'api/exercises/importar',
      inputs.map((i) => i.toJson()).toList(), (d) => ExerciseImportResult.fromJson(d as Json));

  /// O modelo de importação (planilha/CSV) como bytes.
  Future<ApiResult<Uint8List>> downloadImportTemplate(String formato) async {
    try {
      final r = await _api.send(() => http.Request('GET', _api.baseUrl.resolve('api/exercises/importar/modelo?formato=$formato')));
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? ApiClient.defaultError);
      return ApiResult.ok(r.bodyBytes);
    } catch (_) {
      return const ApiResult.fail('Não foi possível baixar o modelo.');
    }
  }

  // --- Planos ---

  Future<ApiResult<List<WorkoutPlanSummary>>> listPlans([String? studentId]) =>
      _get(studentId == null ? 'api/workout-plans' : 'api/workout-plans?studentId=$studentId', _summaries);

  Future<ApiResult<List<WorkoutPlanSummary>>> listTemplatePlans() => _get('api/workout-plans?templatesOnly=true', _summaries);

  Future<ApiResult<WorkoutPlan>> getPlan(String id) => _get('api/workout-plans/$id', _plan);

  Future<ApiResult<List<MuscleSetSummary>>> getMuscleSummary(String? ownerId, String? excludePlanId) {
    final query = [if (ownerId != null) 'ownerId=$ownerId', if (excludePlanId != null) 'excludePlanId=$excludePlanId'];
    return _get('api/workout-plans/muscle-summary${query.isEmpty ? '' : '?${query.join('&')}'}',
        (d) => jsonList(d, MuscleSetSummary.fromJson));
  }

  /// A tela de treino monta o rascunho no aparelho e precisa só da rotina.
  Future<ApiResult<RoutineView>> getRoutine(String routineId) =>
      _get('api/workout-plans/routines/$routineId', (d) => RoutineView.fromJson(d as Json));

  Future<ApiResult<WorkoutPlan>> createPlan(CreateWorkoutPlanRequest request) =>
      _send('POST', 'api/workout-plans', request.toJson(), _plan);

  Future<ApiResult<WorkoutPlan>> updatePlan(String id, UpdateWorkoutPlanRequest request) =>
      _send('PUT', 'api/workout-plans/$id', request.toJson(), _plan);

  Future<ApiResult<bool>> deactivatePlan(String id) => _api.callNoContent('POST', 'api/workout-plans/$id/deactivate');

  Future<ApiResult<List<VolumeGoal>>> getVolumeGoals(String? ownerId) => _get(
      ownerId == null ? 'api/workout-plans/volume-goals' : 'api/workout-plans/volume-goals?ownerId=$ownerId', _goals);

  Future<ApiResult<List<VolumeGoal>>> saveVolumeGoals(String? ownerId, List<VolumeGoal> goals) => _send(
      'PUT',
      ownerId == null ? 'api/workout-plans/volume-goals' : 'api/workout-plans/volume-goals?ownerId=$ownerId',
      {'goals': goals.map((g) => g.toJson()).toList()},
      _goals);

  // --- Desempenho ---

  Future<ApiResult<List<PerformanceSession>>> getPerformance(String? studentId, DateTime? from, DateTime? to) => _get(
      'api/workout-sessions/performance${periodQuery(studentId, from, to)}', (d) => jsonList(d, PerformanceSession.fromJson));

  Future<ApiResult<List<PerformanceBaseline>>> getPerformanceBaseline(String? studentId, DateTime before) => _get(
      'api/workout-sessions/performance/baseline?before=${formatDateOnly(before)}${studentId == null ? '' : '&studentId=$studentId'}',
      (d) => jsonList(d, PerformanceBaseline.fromJson));

  // --- Biblioteca ---

  Future<ApiResult<List<PlanFolder>>> listPlanFolders() => _get('api/plan-folders', (d) => jsonList(d, PlanFolder.fromJson));

  Future<ApiResult<PlanFolder>> createPlanFolder(String name) =>
      _send('POST', 'api/plan-folders', {'name': name}, (d) => PlanFolder.fromJson(d as Json));

  Future<ApiResult<PlanFolder>> renamePlanFolder(String id, String name) =>
      _send('PUT', 'api/plan-folders/$id', {'name': name}, (d) => PlanFolder.fromJson(d as Json));

  Future<ApiResult<bool>> deletePlanFolder(String id) => _api.callNoContent('DELETE', 'api/plan-folders/$id');

  Future<ApiResult<bool>> placeTemplate(String planId, String? folderId, String? sex) =>
      _api.callNoContent('PUT', 'api/workout-plans/$planId/library', body: {'folderId': folderId, 'sex': sex});

  Future<ApiResult<ClutchPrograms>> listClutchPrograms() =>
      _get('api/clutch-programs', (d) => ClutchPrograms.fromJson(d as Json));

  Future<ApiResult<List<ClutchApplyResult>>> applyClutchProgram(String programId, String level, List<String> studentIds) =>
      _send('POST', 'api/clutch-programs/${Uri.encodeComponent(programId)}/${Uri.encodeComponent(level)}/apply',
          {'studentIds': studentIds}, (d) => jsonList(d, ClutchApplyResult.fromJson));

  Future<ApiResult<WorkoutPlan>> copyClutchProgram(String programId, String level) =>
      _send('POST', 'api/clutch-programs/${Uri.encodeComponent(programId)}/${Uri.encodeComponent(level)}/copy', null, _plan);

  // --- Métodos e preferências do personal ---

  Future<ApiResult<List<TrainingMethodView>>> listTrainingMethods() =>
      _get('api/training-methods', (d) => jsonList(d, TrainingMethodView.fromJson));

  Future<ApiResult<TrainingMethodView>> createTrainingMethod(SaveTrainingMethodInput input) =>
      _send('POST', 'api/training-methods', input.toJson(), (d) => TrainingMethodView.fromJson(d as Json));

  Future<ApiResult<ProfessionalPreferences>> getProfessionalPreferences() =>
      _get('api/professional-preferences', (d) => ProfessionalPreferences.fromJson(d as Json));

  Future<ApiResult<ProfessionalPreferences>> saveProfessionalPreferences(ProfessionalPreferences preferences) =>
      _send('PUT', 'api/professional-preferences', preferences.toJson(), (d) => ProfessionalPreferences.fromJson(d as Json));

  // --- Sessões ---

  /// Único ponto em que um treino chega ao servidor: já concluído e inteiro.
  Future<ApiResult<WorkoutSession>> createCompletedSession(CreateCompletedSessionRequest request) =>
      _send('POST', 'api/workout-sessions/completed', request.toJson(), (d) => WorkoutSession.fromJson(d as Json));

  Future<ApiResult<WorkoutSession>> getSession(String sessionId) =>
      _get('api/workout-sessions/$sessionId', (d) => WorkoutSession.fromJson(d as Json));

  /// A última sessão pode não existir: sucesso com valor nulo.
  Future<ApiResult<WorkoutSession>> getLastSession(String routineId) => _api.call(
      'GET', 'api/workout-sessions/last?routineId=$routineId', parse: (d) => WorkoutSession.fromJson(d as Json), allowNull: true);

  Future<ApiResult<List<LastExerciseSets>>> getLastSetsByExercise(String routineId) =>
      _get('api/workout-sessions/last-sets?routineId=$routineId', (d) => jsonList(d, LastExerciseSets.fromJson));

  Future<ApiResult<List<WorkoutSessionSummary>>> listMySessions() =>
      _get('api/workout-sessions/mine', (d) => jsonList(d, WorkoutSessionSummary.fromJson));

  /// Sem dono = o próprio usuário (a API resolve pelo token).
  Future<ApiResult<List<WorkoutSessionSummary>>> listSessions(String? ownerId, {int page = 1, int pageSize = 50}) => _get(
      'api/workout-sessions?${ownerId == null ? '' : 'ownerId=$ownerId&'}page=$page&pageSize=$pageSize',
      (d) => jsonList(d, WorkoutSessionSummary.fromJson));

  Future<ApiResult<WorkoutHistoryPage>> getWorkoutHistory(String ownerId, int page, [int pageSize = 20]) => _get(
      'api/workout-sessions/history?ownerId=$ownerId&page=$page&pageSize=$pageSize', (d) => WorkoutHistoryPage.fromJson(d as Json));

  // --- Progressão ---

  Future<ApiResult<List<ExerciseProgression>>> getProgression({String? studentId, DateTime? from, DateTime? to}) => _get(
      'api/workout-sessions/progression${periodQuery(studentId, from, to)}', (d) => jsonList(d, ExerciseProgression.fromJson));

  Future<ApiResult<List<RoutineProgression>>> getProgressionByRoutine({String? studentId, DateTime? from, DateTime? to}) =>
      _get('api/workout-sessions/progression/by-routine${periodQuery(studentId, from, to)}',
          (d) => jsonList(d, RoutineProgression.fromJson));

  // --- Conquistas ---

  Future<ApiResult<List<Achievement>>> getAchievements() => _get('api/achievements', (d) => jsonList(d, Achievement.fromJson));

  Future<ApiResult<bool>> markAchievementsSeen() => _api.callNoContent('POST', 'api/achievements/vistas');

  // --- Envio de arquivo ---

  Future<ApiResult<T>> _multipart<T>(String path, Map<String, MediaUpload> files, T Function(dynamic) parse) async {
    try {
      final r = await _api.send(() {
        final request = http.MultipartRequest('POST', _api.baseUrl.resolve(path));
        for (final MapEntry(key: field, value: f) in files.entries) {
          MediaType? type;
          try {
            type = MediaType.parse(f.contentType);
          } catch (_) {}
          request.files.add(http.MultipartFile.fromBytes(field, f.bytes, filename: f.fileName, contentType: type));
        }
        return request;
      });
      if (r.statusCode < 200 || r.statusCode >= 300) return ApiResult.fail(readError(r) ?? ApiClient.defaultError);
      try {
        final data = (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['data'];
        if (data != null) return ApiResult.ok(parse(data));
      } catch (_) {}
      return const ApiResult.fail('Resposta inesperada do servidor.');
    } on TimeoutException {
      return const ApiResult.fail('O servidor demorou para responder.');
    } on Exception {
      return const ApiResult.fail('Não foi possível conectar ao servidor.');
    }
  }
}
