import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../app/guid.dart';
import 'training_models.dart';

// `WorkoutDraft.cs`: o treino em andamento. Vive só no aparelho até o usuário concluir — só
// então vira registro na API. Mutável: o usuário edita as séries ao longo do treino e o
// rascunho é regravado a cada mudança.
//
// O JSON guardado usa os nomes em PascalCase, como o `JsonSerializer.Serialize` padrão do
// APP grava o mesmo rascunho.

double? _d(Object? v) => (v as num?)?.toDouble();

class WorkoutDraft {
  WorkoutDraft({
    required this.routineId,
    this.routineName = '',
    this.routineNotes,
    this.planName,
    this.ownerId,
    required this.startedAt,
    List<DraftExercise>? exercises,
  }) : exercises = exercises ?? [];

  factory WorkoutDraft.fromJson(Json j) => WorkoutDraft(
        routineId: j['RoutineId'] as String,
        routineName: j['RoutineName'] as String? ?? '',
        routineNotes: j['RoutineNotes'] as String?,
        planName: j['PlanName'] as String?,
        ownerId: j['OwnerId'] as String?,
        startedAt: DateTime.parse(j['StartedAt'] as String),
        exercises: [for (final e in (j['Exercises'] as List?) ?? const []) DraftExercise.fromJson(e as Json)],
      );

  String routineId;
  String routineName;
  String? routineNotes;

  /// Plano da rotina ("Seu 4º treino no plano"). Nulo em rascunho antigo.
  String? planName;

  /// Dono do plano (o aluno, quando o personal conduz). Nulo em rascunho antigo.
  String? ownerId;

  /// Início do treino. Base do cronômetro, que precisa sobreviver a fechar o app.
  DateTime startedAt;
  List<DraftExercise> exercises;

  bool get hasAdHoc => exercises.any((e) => e.isAdHoc);
  bool get hasAnyRecordedSet => exercises.any((e) => e.sets.any((s) => s.recorded));

  double get totalVolume => exercises
      .expand((e) => e.sets)
      .where((s) => s.recorded)
      .fold(0.0, (sum, s) => sum + (s.weight ?? 0) * (s.reps ?? 0));

  int get recordedSetCount => exercises.fold(0, (sum, e) => sum + e.sets.where((s) => s.recorded).length);

  /// Séries registradas sem aquecimento (o aviso de PSE 0–1 olha estas).
  int get recordedWorkSetCount =>
      exercises.fold(0, (sum, e) => sum + e.sets.where((s) => s.recorded && s.setType != 'warmup').length);

  Json toJson() => {
        'RoutineId': routineId,
        'RoutineName': routineName,
        'RoutineNotes': routineNotes,
        'PlanName': planName,
        'OwnerId': ownerId,
        'StartedAt': startedAt.toUtc().toIso8601String(),
        'Exercises': exercises.map((e) => e.toJson()).toList(),
      };
}

class DraftExercise {
  DraftExercise({
    String? localId,
    this.routineExerciseId,
    this.exerciseId,
    this.catalogExerciseId,
    this.exerciseName = '',
    this.notes,
    this.trackingType = ExerciseTracking.weightReps,
    this.circuitId,
    this.combinationType,
    this.exerciseMethod,
    List<PlannedSet>? plannedSets,
    this.restSecondsOverride,
    List<DraftSet>? sets,
    this.skipped = false,
    this.executionOrder,
    this.original,
  })  : localId = localId ?? newGuid(),
        plannedSets = plannedSets ?? [],
        sets = sets ?? [];

  factory DraftExercise.fromJson(Json j) => DraftExercise(
        localId: j['LocalId'] as String?,
        routineExerciseId: j['RoutineExerciseId'] as String?,
        exerciseId: j['ExerciseId'] as String?,
        catalogExerciseId: j['CatalogExerciseId'] as String?,
        exerciseName: j['ExerciseName'] as String? ?? '',
        notes: j['Notes'] as String?,
        trackingType: j['TrackingType'] as String? ?? ExerciseTracking.weightReps,
        circuitId: j['CircuitId'] as String?,
        combinationType: j['CombinationType'] as String?,
        exerciseMethod: j['ExerciseMethod'] as String?,
        plannedSets: [for (final s in (j['PlannedSets'] as List?) ?? const []) _plannedFromJson(s as Json)],
        restSecondsOverride: j['RestSecondsOverride'] as int?,
        sets: [for (final s in (j['Sets'] as List?) ?? const []) DraftSet.fromJson(s as Json)],
        skipped: j['Skipped'] as bool? ?? false,
        executionOrder: j['ExecutionOrder'] as int?,
        original: j['Original'] == null ? null : DraftOriginal.fromJson(j['Original'] as Json),
      );

  /// Identidade local da linha; não existe no servidor até o treino ser concluído.
  String localId;

  /// Preenchido quando o exercício vem do plano.
  String? routineExerciseId;

  /// Preenchido quando é avulso (adicionado durante a execução).
  String? exerciseId;

  /// O exercício do CATÁLOGO por trás da linha (animação e passo a passo). Campo próprio:
  /// [exerciseId] significa "avulso" no envio da sessão.
  String? catalogExerciseId;

  String exerciseName;
  String? notes;

  /// Vem do catálogo; decide quais campos a linha de série mostra.
  String trackingType;
  String? circuitId;

  /// Tipo da combinação e método do exercício, para o aluno ver a instrução.
  String? combinationType, exerciseMethod;

  bool get isAdHoc => routineExerciseId == null && exerciseId != null;

  /// Séries prescritas no plano — alimentam o timer de descanso.
  List<PlannedSet> plannedSets;

  /// Nulo usa o descanso prescrito em cada série; preenchido substitui todas nesta sessão.
  int? restSecondsOverride;
  List<DraftSet> sets;

  /// Pulado hoje: vai para o personal sem séries.
  bool skipped;

  /// Ordem real em que o aluno começou este exercício (1, 2, 3…).
  int? executionOrder;

  /// Troca do dia: o que era antes da primeira troca. Nulo quando não foi trocado.
  DraftOriginal? original;

  Json toJson() => {
        'LocalId': localId,
        'RoutineExerciseId': routineExerciseId,
        'ExerciseId': exerciseId,
        'CatalogExerciseId': catalogExerciseId,
        'ExerciseName': exerciseName,
        'Notes': notes,
        'TrackingType': trackingType,
        'CircuitId': circuitId,
        'CombinationType': combinationType,
        'ExerciseMethod': exerciseMethod,
        'PlannedSets': plannedSets.map(_plannedToJson).toList(),
        'RestSecondsOverride': restSecondsOverride,
        'Sets': sets.map((s) => s.toJson()).toList(),
        'Skipped': skipped,
        'ExecutionOrder': executionOrder,
        'Original': original?.toJson(),
      };
}

/// O exercício do plano antes da troca do dia.
class DraftOriginal {
  DraftOriginal({this.routineExerciseId, this.catalogExerciseId, this.exerciseName = '', this.trackingType = ExerciseTracking.weightReps});
  factory DraftOriginal.fromJson(Json j) => DraftOriginal(
        routineExerciseId: j['RoutineExerciseId'] as String?,
        catalogExerciseId: j['CatalogExerciseId'] as String?,
        exerciseName: j['ExerciseName'] as String? ?? '',
        trackingType: j['TrackingType'] as String? ?? ExerciseTracking.weightReps,
      );
  String? routineExerciseId, catalogExerciseId;
  String exerciseName, trackingType;
  Json toJson() => {
        'RoutineExerciseId': routineExerciseId,
        'CatalogExerciseId': catalogExerciseId,
        'ExerciseName': exerciseName,
        'TrackingType': trackingType,
      };
}

/// Etapa de uma série com método (drop, rest-pause…), com carga e reps próprias.
class DraftStage {
  DraftStage({this.label = '', this.weight, this.reps, this.pauseSeconds = 0});
  factory DraftStage.fromJson(Json j) => DraftStage(
      label: j['Label'] as String? ?? '', weight: _d(j['Weight']), reps: j['Reps'] as int?, pauseSeconds: j['PauseSeconds'] as int? ?? 0);
  String label;
  double? weight;
  int? reps;
  int pauseSeconds;
  Json toJson() => {'Label': label, 'Weight': weight, 'Reps': reps, 'PauseSeconds': pauseSeconds};
}

class DraftSet {
  DraftSet({
    this.weight,
    this.reps,
    this.durationSeconds,
    this.stopwatchStarted = false,
    this.speed,
    this.distanceMeters,
    this.setType = 'normal',
    this.wentToFailure = false,
    this.recorded = false,
    List<DraftStage>? stages,
    this.band,
  }) : stages = stages ?? [];

  factory DraftSet.fromJson(Json j) => DraftSet(
        weight: _d(j['Weight']),
        reps: j['Reps'] as int?,
        durationSeconds: j['DurationSeconds'] as int?,
        stopwatchStarted: j['StopwatchStarted'] as bool? ?? false,
        speed: _d(j['Speed']),
        distanceMeters: j['DistanceMeters'] as int?,
        setType: j['SetType'] as String? ?? 'normal',
        wentToFailure: j['WentToFailure'] as bool? ?? false,
        recorded: j['Recorded'] as bool? ?? false,
        stages: [for (final s in (j['Stages'] as List?) ?? const []) DraftStage.fromJson(s as Json)],
        band: j['Band'] as String?,
      );

  double? weight;
  int? reps;

  /// Duração da série, para exercícios cronometrados (esteira, prancha).
  int? durationSeconds;

  /// O cronômetro já rodou nesta série: antes disso a duração é só a sugestão.
  bool stopwatchStarted;

  /// A tela edita minutos e segundos separados; estes só projetam [durationSeconds].
  int? get durationMinutes => durationSeconds == null ? null : durationSeconds! ~/ 60;
  set durationMinutes(int? value) => durationSeconds = (value ?? 0) * 60 + (durationSeconds ?? 0) % 60;

  int? get durationRemainderSeconds => durationSeconds == null ? null : durationSeconds! % 60;
  set durationRemainderSeconds(int? value) => durationSeconds = (durationSeconds ?? 0) ~/ 60 * 60 + (value ?? 0);

  /// Velocidade da execução (km/h). Só usada em exercício de tempo.
  double? speed;

  /// Distância da série em metros (trenó, farmer walk).
  int? distanceMeters;
  String setType;
  bool wentToFailure;

  /// Registrada = o usuário confirmou a série. As não registradas não sobem para a API.
  bool recorded;

  /// Etapas do método da série, semeadas da prescrição.
  List<DraftStage> stages;

  /// Elástico: leve, medio ou forte (no lugar da carga).
  String? band;

  Json toJson() => {
        'Weight': weight,
        'Reps': reps,
        'DurationSeconds': durationSeconds,
        'StopwatchStarted': stopwatchStarted,
        'Speed': speed,
        'DistanceMeters': distanceMeters,
        'SetType': setType,
        'WentToFailure': wentToFailure,
        'Recorded': recorded,
        'Stages': stages.map((s) => s.toJson()).toList(),
        'Band': band,
      };
}

// PlannedSet é imutável e lido em camelCase da API; no rascunho ele vai no mesmo formato
// PascalCase do resto.
Json _plannedToJson(PlannedSet s) => {
      'Id': s.id,
      'SetNumber': s.setNumber,
      'TargetReps': s.targetReps,
      'TargetLoad': s.targetLoad,
      'SetType': s.setType,
      'RestSeconds': s.restSeconds,
      'TargetDurationSeconds': s.targetDurationSeconds,
      'TargetDistanceMeters': s.targetDistanceMeters,
      'TargetRepsMax': s.targetRepsMax,
      'TargetSpeed': s.targetSpeed,
      'Rir': s.rir,
      'Factor': s.factor,
      'DeltaReps': s.deltaReps,
      'LockedManual': s.lockedManual,
      'MethodKey': s.methodKey,
      'Stages': s.stages
          ?.map((st) => {
                'Label': st.label,
                'Factor': st.factor,
                'Load': st.load,
                'Reps': st.reps,
                'PauseSeconds': st.pauseSeconds,
                'LockedManual': st.lockedManual,
              })
          .toList(),
    };

PlannedSet _plannedFromJson(Json j) => PlannedSet(
      id: j['Id'] as String,
      setNumber: j['SetNumber'] as int,
      targetReps: j['TargetReps'] as int?,
      targetLoad: _d(j['TargetLoad']),
      setType: j['SetType'] as String? ?? 'normal',
      restSeconds: j['RestSeconds'] as int?,
      targetDurationSeconds: j['TargetDurationSeconds'] as int?,
      targetRepsMax: j['TargetRepsMax'] as int?,
      targetSpeed: _d(j['TargetSpeed']),
      targetDistanceMeters: j['TargetDistanceMeters'] as int?,
      rir: j['Rir'] as String?,
      factor: _d(j['Factor']),
      deltaReps: j['DeltaReps'] as int? ?? 0,
      lockedManual: j['LockedManual'] as bool? ?? false,
      methodKey: j['MethodKey'] as String?,
      stages: (j['Stages'] as List?)
          ?.map((st) => st as Json)
          .map((st) => PlannedSetStage(st['Label'] as String, _d(st['Factor'])!, _d(st['Load']), st['Reps'] as String?,
              st['PauseSeconds'] as int? ?? 0, st['LockedManual'] as bool? ?? false))
          .toList(),
    );

/// `IWorkoutDraftStore`: onde o treino em andamento fica no aparelho.
abstract class WorkoutDraftStore {
  Future<WorkoutDraft?> load();
  Future<void> save(WorkoutDraft draft);
  Future<void> clear();
}

/// `PreferencesWorkoutDraftStore` do MAUI: preferências nativas (SharedPreferences /
/// NSUserDefaults). Rascunho de treino não é segredo, então não vai para o armazenamento seguro.
class PreferencesWorkoutDraftStore implements WorkoutDraftStore {
  PreferencesWorkoutDraftStore(this._prefs);

  static const key = 'sistemapersonal.workoutDraft';
  final SharedPreferences _prefs;

  @override
  Future<WorkoutDraft?> load() async {
    final json = _prefs.getString(key);
    if (json == null || json.trim().isEmpty) return null;
    try {
      return WorkoutDraft.fromJson(jsonDecode(json) as Json);
    } catch (_) {
      // Rascunho corrompido: descarta em vez de travar o início de outro treino.
      await _prefs.remove(key);
      return null;
    }
  }

  @override
  Future<void> save(WorkoutDraft draft) => _prefs.setString(key, jsonEncode(draft.toJson()));

  @override
  Future<void> clear() => _prefs.remove(key);
}

/// Para testes.
class MemoryWorkoutDraftStore implements WorkoutDraftStore {
  WorkoutDraft? draft;

  @override
  Future<WorkoutDraft?> load() async => draft;

  @override
  Future<void> save(WorkoutDraft draft) async => this.draft = draft;

  @override
  Future<void> clear() async => draft = null;
}
