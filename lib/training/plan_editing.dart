import 'training_methods.dart';
import 'training_models.dart';

// `PlanEditing.cs`: estado editável do montador de plano (exercício → séries → etapas).
// Público para que o motor de métodos ([TrainingMethods]) seja testado sem a tela.

class PlanExerciseDraft {
  PlanExerciseDraft({
    this.id,
    this.exerciseId = '',
    this.notes,
    this.circuitId,
    this.combinationType,
    this.exerciseMethod,
    this.methodParams,
    List<PlanSetDraft>? sets,
  }) : sets = sets ?? [PlanSetDraft(setNumber: 1)];

  String? id;
  String exerciseId;
  String? notes;
  String? circuitId;

  /// Biset, pré/pós-exaustão, triset ou circuito. Nulo = pelo nº de exercícios.
  String? combinationType;

  /// Método do exercício (pirâmide, top set…) ou "meu:{id}". Nulo = séries retas.
  String? exerciseMethod;
  String? methodParams;
  List<PlanSetDraft> sets;
}

class PlanSetDraft {
  PlanSetDraft({
    this.id,
    this.setNumber = 0,
    this.targetReps,
    this.targetRepsMax,
    this.targetLoad,
    this.setType = 'normal',
    this.restSeconds,
    this.targetDurationSeconds,
    this.targetSpeed,
    this.targetDistanceMeters,
    this.rir,
    this.factor,
    this.deltaReps = 0,
    this.lockedManual = false,
    this.methodKey,
    List<PlanStageDraft>? stages,
  }) : stages = stages ?? [];

  String? id;
  int setNumber;
  int? targetReps, targetRepsMax;
  double? targetLoad;
  String? setType;
  int? restSeconds;

  /// Duração prescrita em segundos — é assim que a API guarda.
  int? targetDurationSeconds;
  double? targetSpeed;

  /// Distância prescrita em metros (trenó, farmer walk).
  int? targetDistanceMeters;
  String? rir;

  /// Carga em relação à matriz (pirâmide, top set; no aquecimento, o % da matriz).
  double? factor;
  int deltaReps;

  /// Editada à mão: deixa de acompanhar a matriz até "voltar a acompanhar".
  bool lockedManual;

  /// Método do personal ("meu:{id}") aplicado na série.
  String? methodKey;
  List<PlanStageDraft> stages;

  /// A tela edita minuto e segundo separados; estes só projetam [targetDurationSeconds].
  int? get targetDurationMinutes => targetDurationSeconds == null ? null : targetDurationSeconds! ~/ 60;
  set targetDurationMinutes(int? value) => targetDurationSeconds = _combine(value, targetDurationRemainderSeconds);

  int? get targetDurationRemainderSeconds => targetDurationSeconds == null ? null : targetDurationSeconds! % 60;
  set targetDurationRemainderSeconds(int? value) => targetDurationSeconds = _combine(targetDurationMinutes, value);

  bool get isWarmup => setType == 'warmup';

  PlanSetDraft copy() => PlanSetDraft(
        setNumber: setNumber,
        targetReps: targetReps,
        targetRepsMax: targetRepsMax,
        targetLoad: targetLoad,
        setType: setType,
        restSeconds: restSeconds,
        targetDurationSeconds: targetDurationSeconds,
        targetSpeed: targetSpeed,
        targetDistanceMeters: targetDistanceMeters,
        rir: rir,
        factor: factor,
        deltaReps: deltaReps,
        methodKey: methodKey,
        stages: stages.map((s) => s.copy()).toList(),
      );

  // Zerar os dois campos volta para nulo: série sem duração é diferente de duração zero.
  static int? _combine(int? minutes, int? seconds) {
    final total = (minutes ?? 0) * 60 + (seconds ?? 0);
    return total > 0 ? total : null;
  }
}

/// Etapa dentro da série (redução do drop set, mini-série…), com fator sobre a carga da série.
class PlanStageDraft {
  PlanStageDraft({this.label = '', this.factor = 1, this.load, this.reps, this.pauseSeconds = 0, this.lockedManual = false});
  String label;
  double factor;
  double? load;
  String? reps;
  int pauseSeconds;
  bool lockedManual;

  PlanStageDraft copy() => PlanStageDraft(label: label, factor: factor, load: load, reps: reps, pauseSeconds: pauseSeconds);
}

/// Método criado pelo personal ("· meu"). [key] é "meu:{id}", como fica na série.
class TrainingMethodView {
  const TrainingMethodView(this.id, this.key, this.scope, this.name, this.instruction, this.rule);
  factory TrainingMethodView.fromJson(Json j) => TrainingMethodView(j['id'] as String, j['key'] as String,
      j['scope'] as String, j['name'] as String, j['instruction'] as String?, j['rule'] as String? ?? '');
  final String id, key, scope, name, rule;
  final String? instruction;
}

class SaveTrainingMethodInput {
  const SaveTrainingMethodInput(this.scope, this.name, this.instruction, this.rule);
  final String scope, name, rule;
  final String? instruction;
  Json toJson() => {'scope': scope, 'name': name, 'instruction': instruction, 'rule': rule};
}

/// Preferências do profissional: Meu padrão, arredondamento de carga e limites dos alertas.
class ProfessionalPreferences {
  const ProfessionalPreferences({
    this.defaultSets = 3,
    this.defaultRepsMin = 8,
    this.defaultRepsMax = 12,
    this.defaultRestSeconds = 90,
    this.defaultRir = '2',
    this.loadIncrements,
    this.alertInactiveDays = 7,
    this.alertNeverTrainedDays = 3,
    this.alertPlanStaleDays = 42,
    this.alertAssessmentDays = 90,
    this.alertLowAdherencePercent = 50,
    this.assessmentSections,
  });

  factory ProfessionalPreferences.fromJson(Json j) => ProfessionalPreferences(
        defaultSets: j['defaultSets'] as int? ?? 3,
        defaultRepsMin: j['defaultRepsMin'] as int? ?? 8,
        defaultRepsMax: j['defaultRepsMax'] as int? ?? 12,
        defaultRestSeconds: j['defaultRestSeconds'] as int? ?? 90,
        defaultRir: j.containsKey('defaultRir') ? j['defaultRir'] as String? : '2',
        loadIncrements: j['loadIncrements'] as String?,
        alertInactiveDays: j['alertInactiveDays'] as int? ?? 7,
        alertNeverTrainedDays: j['alertNeverTrainedDays'] as int? ?? 3,
        alertPlanStaleDays: j['alertPlanStaleDays'] as int? ?? 42,
        alertAssessmentDays: j['alertAssessmentDays'] as int? ?? 90,
        alertLowAdherencePercent: j['alertLowAdherencePercent'] as int? ?? 50,
        assessmentSections: j['assessmentSections'] as String?,
      );

  final int defaultSets, defaultRepsMin, defaultRepsMax, defaultRestSeconds;
  final String? defaultRir;

  /// JSON {"Máquina":5,…} com os passos de carga do personal (ver [TrainingMethods.increments]).
  final String? loadIncrements;
  final int alertInactiveDays, alertNeverTrainedDays, alertPlanStaleDays, alertAssessmentDays, alertLowAdherencePercent;

  /// "Meu padrão" da avaliação presencial (seções por vírgula); nulo = padrão do app.
  final String? assessmentSections;

  MyDefault get myDefault => MyDefault(defaultSets, defaultRepsMin, defaultRepsMax, defaultRestSeconds, defaultRir);

  Json toJson() => {
        'defaultSets': defaultSets,
        'defaultRepsMin': defaultRepsMin,
        'defaultRepsMax': defaultRepsMax,
        'defaultRestSeconds': defaultRestSeconds,
        'defaultRir': defaultRir,
        'loadIncrements': loadIncrements,
        'alertInactiveDays': alertInactiveDays,
        'alertNeverTrainedDays': alertNeverTrainedDays,
        'alertPlanStaleDays': alertPlanStaleDays,
        'alertAssessmentDays': alertAssessmentDays,
        'alertLowAdherencePercent': alertLowAdherencePercent,
        'assessmentSections': assessmentSections,
      };
}
