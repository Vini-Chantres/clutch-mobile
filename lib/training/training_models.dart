import 'dart:math' as math;

import '../app/format.dart';
import 'achievement_models.dart';
import 'text_key.dart';
import 'training_volume.dart';

// `TrainingModels.cs`: espelham os DTOs de Application.Exercises e Application.Workouts na
// API (JSON em camelCase). `decimal` do C# vira `double`; os arredondamentos que importam
// passam por [roundHalfAway].

typedef Json = Map<String, dynamic>;

double? jsonDouble(Object? v) => (v as num?)?.toDouble();
List<T> jsonList<T>(Object? v, T Function(Json) f) => [for (final i in (v as List?) ?? const []) f(i as Json)];
List<String>? jsonStrings(Object? v) => v == null ? null : [for (final s in v as List) s as String];

/// `Math.Round(v, d, MidpointRounding.AwayFromZero)` sem o erro do binário (2,675 → 2,68).
double roundHalfAway(double v, [int decimals = 0]) {
  final f = math.pow(10, decimals).toDouble();
  return double.parse((v * f).toStringAsFixed(6)).round() / f;
}

/// `ToString("0.##", pt-BR)`: até [maxDecimals] casas, sem zero à direita, vírgula decimal.
String formatDecimalPt(double v, [int maxDecimals = 2]) {
  var s = roundHalfAway(v, maxDecimals).toStringAsFixed(maxDecimals);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  if (s == '-0') s = '0';
  return s.replaceAll('.', ',');
}

/// DateTimeOffset para a API.
String instantToJson(DateTime d) => d.toUtc().toIso8601String();

// --- Catálogo ---

/// `TrackingType` define o que o exercício mede (ver [ExerciseTracking]).
class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    this.muscleGroup,
    this.description,
    this.videoUrl,
    this.trackingType = ExerciseTracking.weightReps,
    this.bodyPart,
    this.equipment,
    this.target,
    this.secondaryMuscles,
    this.instructionSteps,
    this.imageUrl,
    this.animationUrl,
    this.originalName,
    this.defaultVideoUrl,
    this.usesPersonalVideo = false,
    this.youtubeVideoId,
    this.slug,
    this.apparatus,
    this.block,
    this.blockOrder,
    this.hasVideo = false,
    this.hasOfficialVideo = false,
    this.movementPattern,
  });

  factory Exercise.fromJson(Json j) => Exercise(
        id: j['id'] as String,
        name: j['name'] as String,
        muscleGroup: j['muscleGroup'] as String?,
        description: j['description'] as String?,
        videoUrl: j['videoUrl'] as String?,
        trackingType: j['trackingType'] as String? ?? ExerciseTracking.weightReps,
        bodyPart: j['bodyPart'] as String?,
        equipment: j['equipment'] as String?,
        target: j['target'] as String?,
        secondaryMuscles: jsonStrings(j['secondaryMuscles']),
        instructionSteps: jsonStrings(j['instructionSteps']),
        imageUrl: j['imageUrl'] as String?,
        animationUrl: j['animationUrl'] as String?,
        originalName: j['originalName'] as String?,
        defaultVideoUrl: j['defaultVideoUrl'] as String?,
        usesPersonalVideo: j['usesPersonalVideo'] as bool? ?? false,
        youtubeVideoId: j['youtubeVideoId'] as String?,
        slug: j['slug'] as String?,
        apparatus: j['apparatus'] as String?,
        block: j['block'] as String?,
        blockOrder: j['blockOrder'] as int?,
        hasVideo: j['hasVideo'] as bool? ?? false,
        hasOfficialVideo: j['hasOfficialVideo'] as bool? ?? false,
        movementPattern: j['movementPattern'] as String?,
      );

  final String id, name, trackingType;
  final String? muscleGroup, description, videoUrl, bodyPart, equipment, target;
  final List<String>? secondaryMuscles, instructionSteps;

  /// Capa e animação já resolvidas pela API (podem chegar como caminho relativo).
  final String? imageUrl, animationUrl;

  /// Nome canônico em inglês, quando [name] está localizado.
  final String? originalName, defaultVideoUrl, youtubeVideoId, slug, apparatus, block;
  final bool usesPersonalVideo, hasVideo, hasOfficialVideo;
  final int? blockOrder;

  /// Agachamento, puxar vertical…: base dos "parecidos" ao trocar exercício.
  final String? movementPattern;

  /// Só endereço que dá para abrir; caminho relativo sem hospedagem vira nulo.
  String? get capa => _utilizavel(imageUrl);
  String? get animacao => _utilizavel(animationUrl);

  /// Tem algo a ensinar: animação ou passo a passo.
  bool get temInstrucoes =>
      hasVideo ||
      hasOfficialVideo ||
      capa != null ||
      animacao != null ||
      safeVideoUrl != null ||
      youtubeEmbedUrl != null ||
      (instructionSteps?.length ?? 0) > 0 ||
      (description?.trim().isNotEmpty ?? false);

  String? get safeVideoUrl => safeHttpLink(videoUrl);

  String? get youtubeEmbedUrl {
    final id = youtubeVideoId;
    if (id == null || id.length != 11 || !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)) return null;
    return 'https://www.youtube-nocookie.com/embed/$id?playsinline=1&loop=1&playlist=$id';
  }

  String? get nomeOriginal =>
      originalName != null && originalName!.trim().isNotEmpty && originalName!.toLowerCase() != name.toLowerCase()
          ? originalName
          : null;

  static String? _utilizavel(String? url) =>
      url != null && (url.startsWith('http://') || url.startsWith('https://') || url.startsWith('data:')) ? url : null;

  /// Tudo que o filtro da tela vasculha, junto, sem acento e em minúsculas.
  String get textoDeBusca => normalizarBusca([
        name, originalName, muscleGroup, bodyPart, equipment, apparatus, target, ...?secondaryMuscles,
      ].whereType<String>().where((x) => x.trim().isNotEmpty).join(' '));

  static String normalizarBusca(String value) => TextKey.fold(value);
}

class ExerciseInput {
  const ExerciseInput(this.name, this.muscleGroup, this.description, this.videoUrl, this.trackingType,
      {this.bodyPart, this.equipment});
  final String name;
  final String? muscleGroup, description, videoUrl, trackingType, bodyPart, equipment;
  Json toJson() => {
        'name': name,
        'muscleGroup': muscleGroup,
        'description': description,
        'videoUrl': videoUrl,
        'trackingType': trackingType,
        'bodyPart': bodyPart,
        'equipment': equipment,
      };
}

/// Uma linha do arquivo que NÃO entrou, com o índice para achá-la de volta.
class ExerciseImportIssue {
  const ExerciseImportIssue(this.index, this.name, this.reason);
  factory ExerciseImportIssue.fromJson(Json j) =>
      ExerciseImportIssue(j['index'] as int, j['name'] as String?, j['reason'] as String);
  final int index;
  final String? name;
  final String reason;
}

/// Importação em lote: parcial de propósito.
class ExerciseImportResult {
  const ExerciseImportResult(this.created, this.skipped, this.issues, [this.updated = 0]);
  factory ExerciseImportResult.fromJson(Json j) => ExerciseImportResult(j['created'] as int, j['skipped'] as int,
      jsonList(j['issues'], ExerciseImportIssue.fromJson), j['updated'] as int? ?? 0);
  final int created, skipped, updated;
  final List<ExerciseImportIssue> issues;
}

// --- Planos (montar e editar) ---

/// Etapa dentro da série (drop set, rest-pause…). Mesmo formato na ida e na volta.
class PlannedSetStage {
  const PlannedSetStage(this.label, this.factor, this.load, this.reps, this.pauseSeconds, [this.lockedManual = false]);
  factory PlannedSetStage.fromJson(Json j) => PlannedSetStage(j['label'] as String, jsonDouble(j['factor'])!,
      jsonDouble(j['load']), j['reps'] as String?, j['pauseSeconds'] as int? ?? 0, j['lockedManual'] as bool? ?? false);
  final String label;
  final double factor;
  final double? load;
  final String? reps;
  final int pauseSeconds;
  final bool lockedManual;
  Json toJson() => {
        'label': label,
        'factor': factor,
        'load': load,
        'reps': reps,
        'pauseSeconds': pauseSeconds,
        'lockedManual': lockedManual,
      };
}

/// `PlannedSetInput` (criar) e `UpdatePlannedSetInput` (editar): o [id] só existe na
/// edição; sem ele, a série é nova.
class PlannedSetInput {
  const PlannedSetInput({
    this.id,
    required this.setNumber,
    this.targetReps,
    this.targetLoad,
    this.setType,
    this.restSeconds,
    this.targetDurationSeconds,
    this.targetRepsMax,
    this.targetSpeed,
    this.rir,
    this.factor,
    this.deltaReps = 0,
    this.lockedManual = false,
    this.methodKey,
    this.stages,
    this.targetDistanceMeters,
  });
  final String? id;
  final int setNumber;
  final int? targetReps, restSeconds, targetDurationSeconds, targetRepsMax;

  /// Metros (trenó, farmer walk).
  final int? targetDistanceMeters;
  final double? targetLoad, targetSpeed, factor;
  final String? setType, rir, methodKey;
  final int deltaReps;
  final bool lockedManual;
  final List<PlannedSetStage>? stages;
  Json toJson() => {
        if (id != null) 'id': id,
        'setNumber': setNumber,
        'targetReps': targetReps,
        'targetLoad': targetLoad,
        'setType': setType,
        'restSeconds': restSeconds,
        'targetDurationSeconds': targetDurationSeconds,
        'targetRepsMax': targetRepsMax,
        'targetSpeed': targetSpeed,
        'rir': rir,
        'factor': factor,
        'deltaReps': deltaReps,
        'lockedManual': lockedManual,
        'methodKey': methodKey,
        'stages': stages?.map((s) => s.toJson()).toList(),
        'targetDistanceMeters': targetDistanceMeters,
      };
}

/// `RoutineExerciseInput` / `UpdateRoutineExerciseInput`.
class RoutineExerciseInput {
  const RoutineExerciseInput({
    this.id,
    required this.exerciseId,
    this.notes,
    required this.sets,
    this.circuitId,
    this.combinationType,
    this.exerciseMethod,
    this.methodParams,
  });
  final String? id, notes, circuitId, combinationType, exerciseMethod, methodParams;
  final String exerciseId;
  final List<PlannedSetInput> sets;
  Json toJson() => {
        if (id != null) 'id': id,
        'exerciseId': exerciseId,
        'notes': notes,
        'sets': sets.map((s) => s.toJson()).toList(),
        'circuitId': circuitId,
        'combinationType': combinationType,
        'exerciseMethod': exerciseMethod,
        'methodParams': methodParams,
      };
}

/// `RoutineInput` / `UpdateRoutineInput`.
class RoutineInput {
  const RoutineInput({this.id, required this.name, required this.exercises, this.notes, this.studentTitle, this.coverExerciseId});
  final String? id, notes, studentTitle, coverExerciseId;
  final String name;
  final List<RoutineExerciseInput> exercises;
  Json toJson() => {
        if (id != null) 'id': id,
        'name': name,
        'exercises': exercises.map((e) => e.toJson()).toList(),
        'notes': notes,
        'studentTitle': studentTitle,
        'coverExerciseId': coverExerciseId,
      };
}

class CreateWorkoutPlanRequest {
  const CreateWorkoutPlanRequest({
    this.ownerId,
    required this.name,
    this.startDate,
    required this.routines,
    this.isTemplate = false,
    this.workoutsPerWeek,
  });
  final String? ownerId;
  final String name;
  final DateTime? startDate;
  final List<RoutineInput> routines;
  final bool isTemplate;

  /// Nulo = a API usa o nº de rotinas.
  final int? workoutsPerWeek;
  Json toJson() => {
        'ownerId': ownerId,
        'name': name,
        'startDate': startDate == null ? null : instantToJson(startDate!),
        'routines': routines.map((r) => r.toJson()).toList(),
        'isTemplate': isTemplate,
        'workoutsPerWeek': workoutsPerWeek,
      };
}

class UpdateWorkoutPlanRequest {
  const UpdateWorkoutPlanRequest({required this.name, this.startDate, this.endDate, required this.routines, this.workoutsPerWeek});
  final String name;
  final DateTime? startDate, endDate;
  final List<RoutineInput> routines;

  /// Nulo = mantém o valor atual.
  final int? workoutsPerWeek;
  Json toJson() => {
        'name': name,
        'startDate': startDate == null ? null : instantToJson(startDate!),
        'endDate': endDate == null ? null : instantToJson(endDate!),
        'routines': routines.map((r) => r.toJson()).toList(),
        'workoutsPerWeek': workoutsPerWeek,
      };
}

// --- Planos (ler) ---

class PlannedSet {
  const PlannedSet({
    required this.id,
    required this.setNumber,
    this.targetReps,
    this.targetLoad,
    this.setType = 'normal',
    this.restSeconds,
    this.targetDurationSeconds,
    this.targetRepsMax,
    this.targetSpeed,
    this.rir,
    this.factor,
    this.deltaReps = 0,
    this.lockedManual = false,
    this.methodKey,
    this.stages,
    this.targetDistanceMeters,
  });
  factory PlannedSet.fromJson(Json j) => PlannedSet(
        id: j['id'] as String,
        setNumber: j['setNumber'] as int,
        targetReps: j['targetReps'] as int?,
        targetLoad: jsonDouble(j['targetLoad']),
        setType: j['setType'] as String? ?? 'normal',
        restSeconds: j['restSeconds'] as int?,
        targetDurationSeconds: j['targetDurationSeconds'] as int?,
        targetRepsMax: j['targetRepsMax'] as int?,
        targetSpeed: jsonDouble(j['targetSpeed']),
        rir: j['rir'] as String?,
        factor: jsonDouble(j['factor']),
        deltaReps: j['deltaReps'] as int? ?? 0,
        lockedManual: j['lockedManual'] as bool? ?? false,
        methodKey: j['methodKey'] as String?,
        stages: j['stages'] == null ? null : jsonList(j['stages'], PlannedSetStage.fromJson),
        targetDistanceMeters: j['targetDistanceMeters'] as int?,
      );
  final String id, setType;
  final int setNumber, deltaReps;

  /// Metros (trenó, farmer walk).
  final int? targetDistanceMeters;

  /// Duração em segundos; a tela edita minutos e segundos e converte.
  final int? targetReps, restSeconds, targetDurationSeconds, targetRepsMax;
  final double? targetLoad, targetSpeed, factor;
  final String? rir, methodKey;
  final bool lockedManual;
  final List<PlannedSetStage>? stages;

  String get repetitionLabel => targetReps == null
      ? '—'
      : targetRepsMax != null && targetRepsMax != targetReps
          ? '$targetReps–$targetRepsMax'
          : '$targetReps';
}

class RoutineExerciseView {
  const RoutineExerciseView({
    required this.id,
    required this.exerciseId,
    required this.exerciseName,
    this.muscleGroup,
    this.notes,
    required this.sortOrder,
    this.trackingType = ExerciseTracking.weightReps,
    required this.sets,
    this.circuitId,
    this.combinationType,
    this.exerciseMethod,
    this.methodParams,
    this.equipment,
    this.movementPattern,
  });
  factory RoutineExerciseView.fromJson(Json j) => RoutineExerciseView(
        id: j['id'] as String,
        exerciseId: j['exerciseId'] as String,
        exerciseName: j['exerciseName'] as String,
        muscleGroup: j['muscleGroup'] as String?,
        notes: j['notes'] as String?,
        sortOrder: j['sortOrder'] as int? ?? 0,
        trackingType: j['trackingType'] as String? ?? ExerciseTracking.weightReps,
        sets: jsonList(j['sets'], PlannedSet.fromJson),
        circuitId: j['circuitId'] as String?,
        combinationType: j['combinationType'] as String?,
        exerciseMethod: j['exerciseMethod'] as String?,
        methodParams: j['methodParams'] as String?,
        equipment: j['equipment'] as String?,
        movementPattern: j['movementPattern'] as String?,
      );
  final String id, exerciseId, exerciseName, trackingType;
  final String? muscleGroup, notes, circuitId, combinationType, exerciseMethod, methodParams, equipment, movementPattern;
  final int sortOrder;
  final List<PlannedSet> sets;
}

class RoutineView {
  const RoutineView({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.exercises,
    this.isReadOnly = false,
    this.notes,
    this.ownerId,
    this.studentTitle,
    this.coverExerciseId,
    this.planName,
  });
  factory RoutineView.fromJson(Json j) => RoutineView(
        id: j['id'] as String,
        name: j['name'] as String,
        sortOrder: j['sortOrder'] as int? ?? 0,
        exercises: jsonList(j['exercises'], RoutineExerciseView.fromJson),
        isReadOnly: j['isReadOnly'] as bool? ?? false,
        notes: j['notes'] as String?,
        ownerId: j['ownerId'] as String?,
        studentTitle: j['studentTitle'] as String?,
        coverExerciseId: j['coverExerciseId'] as String?,
        planName: j['planName'] as String?,
      );
  final String id, name;
  final int sortOrder;
  final List<RoutineExerciseView> exercises;
  final bool isReadOnly;
  final String? notes;

  /// Dono do plano e nome do plano: só na leitura da rotina para a execução.
  final String? ownerId, planName;

  /// Título em linguagem do aluno (nulo = automático) e exercício da capa (nulo = automática).
  final String? studentTitle, coverExerciseId;
}

class WorkoutPlan {
  const WorkoutPlan({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.ownerName,
    required this.createdById,
    required this.startDate,
    this.endDate,
    required this.active,
    required this.routines,
    this.isReadOnly = false,
    this.isTemplate = false,
    this.isGlobalTemplate = false,
    this.workoutsPerWeek = 0,
    this.generatedByAi = false,
    this.seasonId,
  });
  factory WorkoutPlan.fromJson(Json j) => WorkoutPlan(
        id: j['id'] as String,
        name: j['name'] as String,
        ownerId: j['ownerId'] as String,
        ownerName: j['ownerName'] as String? ?? '',
        createdById: j['createdById'] as String,
        startDate: parseInstant(j['startDate']),
        endDate: parseInstantOrNull(j['endDate']),
        active: j['active'] as bool,
        routines: jsonList(j['routines'], RoutineView.fromJson),
        isReadOnly: j['isReadOnly'] as bool? ?? false,
        isTemplate: j['isTemplate'] as bool? ?? false,
        isGlobalTemplate: j['isGlobalTemplate'] as bool? ?? false,
        workoutsPerWeek: j['workoutsPerWeek'] as int? ?? 0,
        generatedByAi: j['generatedByAi'] as bool? ?? false,
        seasonId: j['seasonId'] as String?,
      );
  final String id, name, ownerId, ownerName, createdById;
  final DateTime startDate;
  final DateTime? endDate;
  final bool active, isReadOnly, isTemplate, isGlobalTemplate, generatedByAi;

  /// Montado por uma temporada: somente leitura, edita-se na sessão dela.
  final String? seasonId;
  final List<RoutineView> routines;

  /// 0 = resposta antiga, sem o campo: quem calcula usa o nº de rotinas.
  final int workoutsPerWeek;
}

class WorkoutPlanSummary {
  const WorkoutPlanSummary({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.ownerName,
    required this.startDate,
    required this.active,
    required this.routineCount,
    this.isReadOnly = false,
    this.firstRoutineId,
    this.isTemplate = false,
    this.isGlobalTemplate = false,
    this.workoutsPerWeek = 1,
    this.folderId,
    this.librarySex,
    this.endDate,
    this.createdById,
    this.generatedByAi = false,
    this.seasonId,
  });
  factory WorkoutPlanSummary.fromJson(Json j) => WorkoutPlanSummary(
        id: j['id'] as String,
        name: j['name'] as String,
        ownerId: j['ownerId'] as String,
        ownerName: j['ownerName'] as String? ?? '',
        startDate: parseInstant(j['startDate']),
        active: j['active'] as bool,
        routineCount: j['routineCount'] as int? ?? 0,
        isReadOnly: j['isReadOnly'] as bool? ?? false,
        firstRoutineId: j['firstRoutineId'] as String?,
        isTemplate: j['isTemplate'] as bool? ?? false,
        isGlobalTemplate: j['isGlobalTemplate'] as bool? ?? false,
        workoutsPerWeek: j['workoutsPerWeek'] as int? ?? 1,
        folderId: j['folderId'] as String?,
        librarySex: j['librarySex'] as String?,
        endDate: parseInstantOrNull(j['endDate']),
        createdById: j['createdById'] as String?,
        generatedByAi: j['generatedByAi'] as bool? ?? false,
        seasonId: j['seasonId'] as String?,
      );
  final String id, name, ownerId, ownerName;
  final DateTime startDate;
  final bool active, isReadOnly, isTemplate, isGlobalTemplate, generatedByAi;

  /// Montado por uma temporada: somente leitura, edita-se na sessão dela.
  final String? seasonId;
  final int routineCount, workoutsPerWeek;
  final String? firstRoutineId;

  /// Lugar na Biblioteca de treinos (só treino padrão). Sem pasta = "Sem pasta".
  final String? folderId, librarySex;

  /// Histórico de treinos do aluno: quando saiu de uso e quem montou.
  final DateTime? endDate;
  final String? createdById;
}

class MuscleSetSummary {
  const MuscleSetSummary(this.muscleGroup, this.setCount);
  factory MuscleSetSummary.fromJson(Json j) => MuscleSetSummary(j['muscleGroup'] as String, jsonDouble(j['setCount'])!);
  final String muscleGroup;
  final double setCount;
}

/// Meta de séries semanais de um grupo muscular (mín. e/ou máx.).
class VolumeGoal {
  const VolumeGoal(this.group, this.min, this.max);
  factory VolumeGoal.fromJson(Json j) => VolumeGoal(j['group'] as String, jsonDouble(j['min']), jsonDouble(j['max']));
  final String group;
  final double? min, max;
  Json toJson() => {'group': group, 'min': min, 'max': max};
}

// --- Desempenho ---

class PerformanceSet {
  const PerformanceSet(this.setNumber, this.setType, this.usedWeight, this.performedReps, this.executionTimeSeconds);
  factory PerformanceSet.fromJson(Json j) => PerformanceSet(j['setNumber'] as int, j['setType'] as String? ?? 'normal',
      jsonDouble(j['usedWeight']), j['performedReps'] as int?, j['executionTimeSeconds'] as int?);
  final int setNumber;
  final String setType;
  final double? usedWeight;
  final int? performedReps, executionTimeSeconds;
}

class PerformanceExercise {
  const PerformanceExercise(this.exerciseId, this.exerciseName, this.trackingType, this.isAdHoc, this.sets);
  factory PerformanceExercise.fromJson(Json j) => PerformanceExercise(j['exerciseId'] as String, j['exerciseName'] as String,
      j['trackingType'] as String? ?? ExerciseTracking.weightReps, j['isAdHoc'] as bool? ?? false,
      jsonList(j['sets'], PerformanceSet.fromJson));
  final String exerciseId, exerciseName, trackingType;
  final bool isAdHoc;
  final List<PerformanceSet> sets;
}

/// O que veio antes do período, por plano e exercício.
class PerformanceBaseline {
  const PerformanceBaseline({
    required this.planId,
    required this.exerciseId,
    required this.firstDate,
    this.firstWeightScore,
    this.firstReps,
    this.firstSeconds,
    this.bestWeightScore,
    this.bestReps,
    this.bestSeconds,
  });
  factory PerformanceBaseline.fromJson(Json j) => PerformanceBaseline(
        planId: j['planId'] as String,
        exerciseId: j['exerciseId'] as String,
        firstDate: parseInstant(j['firstDate']),
        firstWeightScore: jsonDouble(j['firstWeightScore']),
        firstReps: j['firstReps'] as int?,
        firstSeconds: j['firstSeconds'] as int?,
        bestWeightScore: jsonDouble(j['bestWeightScore']),
        bestReps: j['bestReps'] as int?,
        bestSeconds: j['bestSeconds'] as int?,
      );
  final String planId, exerciseId;
  final DateTime firstDate;
  final double? firstWeightScore, bestWeightScore;
  final int? firstReps, firstSeconds, bestReps, bestSeconds;
}

class PerformanceSession {
  const PerformanceSession(this.id, this.routineId, this.routineName, this.planId, this.planName, this.date, this.exercises);
  factory PerformanceSession.fromJson(Json j) => PerformanceSession(
        j['id'] as String,
        j['routineId'] as String,
        j['routineName'] as String? ?? '',
        j['planId'] as String,
        j['planName'] as String? ?? '',
        parseInstant(j['date']),
        jsonList(j['exercises'], PerformanceExercise.fromJson),
      );
  final String id, routineId, routineName, planId, planName;

  /// Já na hora local.
  final DateTime date;
  final List<PerformanceExercise> exercises;
}

/// Volume do treino em séries por músculo, para o montador e o resumo da rotina.
abstract final class MuscleVolume {
  /// Mesma regra do [TrainingVolume]: principal 1, secundário ½; sem fator semanal.
  static List<MuscleSetSummary> summarize(
      Iterable<({String exerciseId, String? muscleGroup, int sets})> items, List<Exercise> catalog) {
    final byPart = TrainingVolume.compute(
            items.map((x) => VolumeItem(x.exerciseId, '', x.muscleGroup, x.sets.toDouble())), catalog, 1)
        .byPart
        .entries
        .where((x) => x.value > 0)
        .toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.toLowerCase().compareTo(b.key.toLowerCase());
      });
    return [for (final x in byPart) MuscleSetSummary(x.key, x.value)];
  }
}

// --- Sessão (registrar treino concluído) ---
// O treino em andamento NÃO vai para a API: vive no aparelho (ver WorkoutDraft) e sobe
// inteiro, de uma vez, quando o usuário conclui.

class CreateCompletedSessionRequest {
  const CreateCompletedSessionRequest({
    required this.routineId,
    required this.startedAt,
    required this.endedAt,
    required this.promoteAddedToRoutine,
    required this.exercises,
    this.restChanges,
    this.perceivedEffort,
    this.observation,
    this.prescriptionChanges,
  });
  final String routineId;
  final DateTime startedAt, endedAt;
  final bool promoteAddedToRoutine;
  final List<CompletedSessionExerciseInput> exercises;
  final List<RoutineExerciseRestChange>? restChanges;
  final int? perceivedEffort;
  final String? observation;
  final List<RoutineExercisePrescriptionChange>? prescriptionChanges;

  CreateCompletedSessionRequest copyWith({
    List<RoutineExerciseRestChange>? restChanges,
    List<RoutineExercisePrescriptionChange>? prescriptionChanges,
  }) =>
      CreateCompletedSessionRequest(
        routineId: routineId,
        startedAt: startedAt,
        endedAt: endedAt,
        promoteAddedToRoutine: promoteAddedToRoutine,
        exercises: exercises,
        restChanges: restChanges ?? this.restChanges,
        perceivedEffort: perceivedEffort,
        observation: observation,
        prescriptionChanges: prescriptionChanges ?? this.prescriptionChanges,
      );

  Json toJson() => {
        'routineId': routineId,
        'startedAt': instantToJson(startedAt),
        'endedAt': instantToJson(endedAt),
        'promoteAddedToRoutine': promoteAddedToRoutine,
        'exercises': exercises.map((e) => e.toJson()).toList(),
        'restChanges': restChanges?.map((e) => e.toJson()).toList(),
        'perceivedEffort': perceivedEffort,
        'observation': observation,
        'prescriptionChanges': prescriptionChanges?.map((e) => e.toJson()).toList(),
      };
}

class RoutineExerciseRestChange {
  const RoutineExerciseRestChange(this.routineExerciseId, this.restSeconds);
  final String routineExerciseId;
  final int restSeconds;
  Json toJson() => {'routineExerciseId': routineExerciseId, 'restSeconds': restSeconds};
}

/// Séries do item do plano como devem ficar ("Atualizar minha rotina").
class RoutineExercisePrescriptionChange {
  const RoutineExercisePrescriptionChange(this.routineExerciseId, this.sets);
  final String routineExerciseId;
  final List<PrescribedSetInput> sets;
  Json toJson() => {'routineExerciseId': routineExerciseId, 'sets': sets.map((s) => s.toJson()).toList()};
}

class PrescribedSetInput {
  const PrescribedSetInput(this.targetReps, this.targetLoad,
      [this.targetDurationSeconds, this.targetSpeed, this.targetDistanceMeters]);
  final int? targetReps, targetDurationSeconds, targetDistanceMeters;
  final double? targetLoad, targetSpeed;
  Json toJson() => {
        'targetReps': targetReps,
        'targetLoad': targetLoad,
        'targetDurationSeconds': targetDurationSeconds,
        'targetSpeed': targetSpeed,
        'targetDistanceMeters': targetDistanceMeters,
      };
}

class CompletedSessionExerciseInput {
  const CompletedSessionExerciseInput({
    this.routineExerciseId,
    this.exerciseId,
    required this.sets,
    this.replacesRoutineExerciseId,
    this.skipped = false,
    this.executionOrder,
  });
  final String? routineExerciseId, exerciseId;
  final List<CompletedSetInput> sets;

  /// Troca do dia: o avulso substituiu este item do plano só nesta sessão.
  final String? replacesRoutineExerciseId;
  final bool skipped;
  final int? executionOrder;
  Json toJson() => {
        'routineExerciseId': routineExerciseId,
        'exerciseId': exerciseId,
        'sets': sets.map((s) => s.toJson()).toList(),
        'replacesRoutineExerciseId': replacesRoutineExerciseId,
        'skipped': skipped,
        'executionOrder': executionOrder,
      };
}

/// Etapa feita (drop, rest-pause, myo, cluster…): rótulo, carga e reps.
class CompletedStageInput {
  const CompletedStageInput(this.label, this.usedWeight, this.performedReps);
  factory CompletedStageInput.fromJson(Json j) =>
      CompletedStageInput(j['label'] as String, jsonDouble(j['usedWeight']), j['performedReps'] as int?);
  final String label;
  final double? usedWeight;
  final int? performedReps;
  Json toJson() => {'label': label, 'usedWeight': usedWeight, 'performedReps': performedReps};
}

class CompletedSetInput {
  const CompletedSetInput({
    required this.setNumber,
    this.usedWeight,
    this.performedReps,
    this.setType,
    this.rpe,
    this.wentToFailure = false,
    this.observation,
    this.executionTimeSeconds,
    this.speed,
    this.stages,
    this.band,
    this.distanceMeters,
  });
  final int setNumber;
  final double? usedWeight, rpe, speed;
  final int? performedReps, executionTimeSeconds, distanceMeters;
  final String? setType, observation;
  final bool wentToFailure;
  final List<CompletedStageInput>? stages;

  /// Elástico: leve, medio ou forte.
  final String? band;
  Json toJson() => {
        'setNumber': setNumber,
        'usedWeight': usedWeight,
        'performedReps': performedReps,
        'setType': setType,
        'rpe': rpe,
        'wentToFailure': wentToFailure,
        'observation': observation,
        'executionTimeSeconds': executionTimeSeconds,
        'speed': speed,
        'stages': stages?.map((s) => s.toJson()).toList(),
        'band': band,
        'distanceMeters': distanceMeters,
      };
}

class PerformedSet {
  const PerformedSet({
    required this.id,
    required this.setNumber,
    this.usedWeight,
    this.performedReps,
    this.setType = 'normal',
    this.completed = true,
    this.rpe,
    this.wentToFailure = false,
    this.observation,
    this.executionTimeSeconds,
    this.speed,
    this.stages,
    this.band,
    this.distanceMeters,
  });
  factory PerformedSet.fromJson(Json j) => PerformedSet(
        id: j['id'] as String,
        setNumber: j['setNumber'] as int,
        usedWeight: jsonDouble(j['usedWeight']),
        performedReps: j['performedReps'] as int?,
        setType: j['setType'] as String? ?? 'normal',
        completed: j['completed'] as bool? ?? true,
        rpe: jsonDouble(j['rpe']),
        wentToFailure: j['wentToFailure'] as bool? ?? false,
        observation: j['observation'] as String?,
        executionTimeSeconds: j['executionTimeSeconds'] as int?,
        speed: jsonDouble(j['speed']),
        stages: j['stages'] == null ? null : jsonList(j['stages'], CompletedStageInput.fromJson),
        band: j['band'] as String?,
        distanceMeters: j['distanceMeters'] as int?,
      );
  final String id, setType;
  final int setNumber;
  final double? usedWeight, rpe, speed;
  final int? performedReps, executionTimeSeconds, distanceMeters;
  final bool completed, wentToFailure;
  final String? observation, band;
  final List<CompletedStageInput>? stages;
}

/// Séries da última vez que o aluno fez o exercício, em qualquer plano (prefill da carga).
class LastExerciseSets {
  const LastExerciseSets(this.exerciseId, this.performedAt, this.sets);
  factory LastExerciseSets.fromJson(Json j) => LastExerciseSets(
      j['exerciseId'] as String, parseInstantOrNull(j['performedAt']), jsonList(j['sets'], PerformedSet.fromJson));
  final String exerciseId;
  final DateTime? performedAt;
  final List<PerformedSet> sets;
}

class SessionExerciseView {
  const SessionExerciseView({
    required this.id,
    this.routineExerciseId,
    this.exerciseId,
    required this.exerciseName,
    required this.isAdHoc,
    this.trackingType = ExerciseTracking.weightReps,
    required this.performedSets,
    required this.plannedSets,
    this.skipped = false,
    this.executionOrder,
    this.replacedExerciseName,
  });
  factory SessionExerciseView.fromJson(Json j) => SessionExerciseView(
        id: j['id'] as String,
        routineExerciseId: j['routineExerciseId'] as String?,
        exerciseId: j['exerciseId'] as String?,
        exerciseName: j['exerciseName'] as String,
        isAdHoc: j['isAdHoc'] as bool? ?? false,
        trackingType: j['trackingType'] as String? ?? ExerciseTracking.weightReps,
        performedSets: jsonList(j['performedSets'], PerformedSet.fromJson),
        plannedSets: jsonList(j['plannedSets'], PlannedSet.fromJson),
        skipped: j['skipped'] as bool? ?? false,
        executionOrder: j['executionOrder'] as int?,
        replacedExerciseName: j['replacedExerciseName'] as String?,
      );
  final String id, exerciseName, trackingType;
  final String? routineExerciseId, exerciseId, replacedExerciseName;
  final bool isAdHoc, skipped;
  final List<PerformedSet> performedSets;
  final List<PlannedSet> plannedSets;
  final int? executionOrder;
}

class WorkoutSession {
  const WorkoutSession({
    required this.id,
    required this.ownerId,
    required this.routineId,
    required this.routineName,
    required this.status,
    this.startedAt,
    this.endedAt,
    required this.exercises,
    this.isReadOnly = false,
    this.perceivedEffort,
    this.observation,
    this.recordedByName,
    this.newAchievements,
  });
  factory WorkoutSession.fromJson(Json j) => WorkoutSession(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        routineId: j['routineId'] as String,
        routineName: j['routineName'] as String? ?? '',
        status: j['status'] as String? ?? '',
        startedAt: parseInstantOrNull(j['startedAt']),
        endedAt: parseInstantOrNull(j['endedAt']),
        exercises: jsonList(j['exercises'], SessionExerciseView.fromJson),
        isReadOnly: j['isReadOnly'] as bool? ?? false,
        perceivedEffort: j['perceivedEffort'] as int?,
        observation: j['observation'] as String?,
        recordedByName: j['recordedByName'] as String?,
        newAchievements: j['newAchievements'] == null ? null : jsonList(j['newAchievements'], AchievementUnlocked.fromJson),
      );
  final String id, ownerId, routineId, routineName, status;
  final DateTime? startedAt, endedAt;
  final List<SessionExerciseView> exercises;
  final bool isReadOnly;
  final int? perceivedEffort;
  final String? observation;

  /// Quem registrou, quando não foi o dono (personal pelo aluno).
  final String? recordedByName;

  /// Só na conclusão: conquistas que este treino completou (a forja).
  final List<AchievementUnlocked>? newAchievements;
}

class WorkoutSessionSummary {
  const WorkoutSessionSummary({
    required this.id,
    required this.routineId,
    required this.routineName,
    required this.status,
    this.startedAt,
    this.endedAt,
    this.isReadOnly = false,
    this.recordedByName,
  });
  factory WorkoutSessionSummary.fromJson(Json j) => WorkoutSessionSummary(
        id: j['id'] as String,
        routineId: j['routineId'] as String,
        routineName: j['routineName'] as String? ?? '',
        status: j['status'] as String? ?? '',
        startedAt: parseInstantOrNull(j['startedAt']),
        endedAt: parseInstantOrNull(j['endedAt']),
        isReadOnly: j['isReadOnly'] as bool? ?? false,
        recordedByName: j['recordedByName'] as String?,
      );
  final String id, routineId, routineName, status;
  final DateTime? startedAt, endedAt;
  final bool isReadOnly;
  final String? recordedByName;
}

/// Treino finalizado na lista do personal: PSE, tempo e carga (sem aquecimento).
class WorkoutHistoryItem {
  const WorkoutHistoryItem({
    required this.id,
    required this.routineName,
    this.startedAt,
    this.endedAt,
    this.perceivedEffort,
    required this.sets,
    required this.tonnage,
    this.recordedByName,
  });
  factory WorkoutHistoryItem.fromJson(Json j) => WorkoutHistoryItem(
        id: j['id'] as String,
        routineName: j['routineName'] as String? ?? '',
        startedAt: parseInstantOrNull(j['startedAt']),
        endedAt: parseInstantOrNull(j['endedAt']),
        perceivedEffort: j['perceivedEffort'] as int?,
        sets: j['sets'] as int? ?? 0,
        tonnage: jsonDouble(j['tonnage']) ?? 0,
        recordedByName: j['recordedByName'] as String?,
      );
  final String id, routineName;
  final DateTime? startedAt, endedAt;
  final int? perceivedEffort;
  final int sets;
  final double tonnage;
  final String? recordedByName;
}

/// Uma página do histórico, com o total e as médias de todos os treinos.
class WorkoutHistoryPage {
  const WorkoutHistoryPage(this.items, this.page, this.pageSize, this.total, this.averageEffort, this.averageMinutes);
  factory WorkoutHistoryPage.fromJson(Json j) => WorkoutHistoryPage(jsonList(j['items'], WorkoutHistoryItem.fromJson),
      j['page'] as int, j['pageSize'] as int, j['total'] as int, jsonDouble(j['averageEffort']), j['averageMinutes'] as int?);
  final List<WorkoutHistoryItem> items;
  final int page, pageSize, total;
  final double? averageEffort;
  final int? averageMinutes;
}

// --- Progressão ---
// Os campos que não se aplicam ao tipo do exercício vêm zerados; quem escolhe a métrica a
// exibir é o cliente, pelo TrackingType.

class ExerciseProgressionPoint {
  const ExerciseProgressionPoint(
      this.sessionDate, this.maxWeight, this.estimatedOneRm, this.volume, this.maxReps, this.totalDurationSeconds);
  factory ExerciseProgressionPoint.fromJson(Json j) => ExerciseProgressionPoint(
        parseInstant(j['sessionDate']),
        jsonDouble(j['maxWeight']) ?? 0,
        jsonDouble(j['estimatedOneRm']) ?? 0,
        jsonDouble(j['volume']) ?? 0,
        j['maxReps'] as int? ?? 0,
        j['totalDurationSeconds'] as int? ?? 0,
      );
  final DateTime sessionDate;
  final double maxWeight, estimatedOneRm, volume;
  final int maxReps, totalDurationSeconds;
}

class ExerciseProgression {
  const ExerciseProgression(this.exerciseId, this.exerciseName, this.trackingType, this.points, [this.isReadOnly = false]);
  factory ExerciseProgression.fromJson(Json j) => ExerciseProgression(
        j['exerciseId'] as String,
        j['exerciseName'] as String,
        j['trackingType'] as String? ?? ExerciseTracking.weightReps,
        jsonList(j['points'], ExerciseProgressionPoint.fromJson),
        j['isReadOnly'] as bool? ?? false,
      );
  final String exerciseId, exerciseName, trackingType;
  final List<ExerciseProgressionPoint> points;
  final bool isReadOnly;
}

/// Progressão fatiada por rotina. [planName] vem vazio se o plano tiver sido removido.
class RoutineProgression {
  const RoutineProgression(this.routineId, this.routineName, this.planName, this.lastSessionAt, this.sessionCount,
      this.exercises, [this.isReadOnly = false]);
  factory RoutineProgression.fromJson(Json j) => RoutineProgression(
        j['routineId'] as String,
        j['routineName'] as String? ?? '',
        j['planName'] as String? ?? '',
        parseInstantOrNull(j['lastSessionAt']),
        j['sessionCount'] as int? ?? 0,
        jsonList(j['exercises'], ExerciseProgression.fromJson),
        j['isReadOnly'] as bool? ?? false,
      );
  final String routineId, routineName, planName;
  final DateTime? lastSessionAt;
  final int sessionCount;
  final List<ExerciseProgression> exercises;
  final bool isReadOnly;
}

abstract final class TrainingFormat {
  /// `m:ss`.
  static String restSeconds(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  /// Duração legível a partir de segundos (12:30, 1:05:00).
  static String duration(int seconds) {
    final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h >= 1 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  }
}

/// Tipos de acompanhamento do catálogo (enum ExerciseTrackingType da API, em minúsculas).
abstract final class ExerciseTracking {
  static const weightReps = 'weightreps';
  static const repsOnly = 'repsonly';
  static const duration = 'duration';
  static const durationSpeed = 'durationspeed';
  static const durationWeight = 'durationweight';
  static const durationWeightDistance = 'durationweightdistance';

  static const all = [
    (value: weightReps, label: 'Carga e repetições', hint: 'Musculação: agachamento, supino'),
    (value: repsOnly, label: 'Só repetições', hint: 'Peso corporal: flexão, barra'),
    (value: duration, label: 'Só tempo', hint: 'Isometria: prancha e exercícios cronometrados'),
    (value: durationWeight, label: 'Tempo e carga', hint: 'Isometria com peso: prancha com anilha, wall-sit com halter'),
    (value: durationSpeed, label: 'Tempo e velocidade', hint: 'Esteira: duração e velocidade por série'),
    (value: durationWeightDistance, label: 'Tempo, carga e distância', hint: 'Trenó, farmer walk: carga, tempo e metros por série'),
  ];

  static String label(String? value) {
    final v = _normalize(value);
    for (final t in all) {
      if (t.value == v) return t.label;
    }
    return 'Carga e repetições';
  }

  /// Exercício com carga (mostra coluna KG).
  static bool hasWeight(String? value) => const [weightReps, durationWeight, durationWeightDistance].contains(_normalize(value));

  /// Exercício com repetições (mostra coluna REPS).
  static bool hasReps(String? value) => !hasDuration(value);

  /// Exercício cronometrado (mostra coluna TEMPO).
  static bool hasDuration(String? value) => const [duration, durationSpeed, durationWeight, durationWeightDistance].contains(_normalize(value));

  /// Exercício com distância (metros): trenó, farmer walk.
  static bool hasDistance(String? value) => _normalize(value) == durationWeightDistance;

  /// Exercício de esteira (velocidade em km/h).
  static bool hasSpeed(String? value) => _normalize(value) == durationSpeed;

  /// Métodos de musculação não se aplicam às séries de esteira.
  static bool hasSetMethod(String? value) => _normalize(value) != durationSpeed;

  // Valor desconhecido ou ausente cai na musculação, igual à API.
  static String _normalize(String? value) => value == null || value.trim().isEmpty ? weightReps : value.toLowerCase();
}
