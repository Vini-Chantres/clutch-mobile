import '../../app/guid.dart';
import '../../training/circuit_layout.dart';
import '../../training/plan_editing.dart';
import '../../training/student_routine_card.dart';
import '../../training/training_methods.dart';
import '../../training/training_models.dart';
import '../../training/text_key.dart';

// Estado e regras do `PlanBuilder.razor`, sem tela: a tela só desenha este modelo e chama
// `setState` depois de cada ação. Assim o comportamento do montador é testado direto.

/// Rotina em edição (`RtB` do APP).
class BuilderRoutine {
  BuilderRoutine({this.id, this.name = '', this.notes, this.studentTitle, this.coverExerciseId, List<PlanExerciseDraft>? exercises})
      : exercises = exercises ?? [];
  String? id;
  String name;
  String? notes, studentTitle, coverExerciseId;
  final List<PlanExerciseDraft> exercises;
}

/// `PlanBuilder.PlanDraft`: o rascunho já validado. [planId] nulo = plano novo.
/// [workoutsPerWeek] nulo: na criação a API usa o nº de rotinas; na edição mantém o atual.
class PlanDraft {
  const PlanDraft(this.planId, this.name, this.routines, [this.workoutsPerWeek]);
  final String? planId;
  final String name;

  /// Rotinas com os Ids do grafo (nulos no que é novo).
  final List<RoutineInput> routines;
  final int? workoutsPerWeek;

  /// `PlanBuilder.ToUpdateRequest`: mantém os Ids para a API casar o que já existe.
  UpdateWorkoutPlanRequest toUpdateRequest() =>
      UpdateWorkoutPlanRequest(name: name, routines: routines, workoutsPerWeek: workoutsPerWeek);

  /// `PlanBuilder.ToCreateRoutines`: o formato de criação não leva Id nenhum.
  List<RoutineInput> toCreateRoutines() => [
        for (final r in routines)
          RoutineInput(
            name: r.name,
            notes: r.notes,
            studentTitle: r.studentTitle,
            coverExerciseId: r.coverExerciseId,
            exercises: [
              for (final e in r.exercises)
                RoutineExerciseInput(
                  exerciseId: e.exerciseId,
                  notes: e.notes,
                  circuitId: e.circuitId,
                  combinationType: e.combinationType,
                  exerciseMethod: e.exerciseMethod,
                  methodParams: e.methodParams,
                  sets: [for (final s in e.sets) _withoutId(s)],
                ),
            ],
          ),
      ];

  static PlannedSetInput _withoutId(PlannedSetInput s) => PlannedSetInput(
        setNumber: s.setNumber,
        targetReps: s.targetReps,
        targetLoad: s.targetLoad,
        setType: s.setType,
        restSeconds: s.restSeconds,
        targetDurationSeconds: s.targetDurationSeconds,
        targetRepsMax: s.targetRepsMax,
        targetSpeed: s.targetSpeed,
        targetDistanceMeters: s.targetDistanceMeters,
        rir: s.rir,
        factor: s.factor,
        deltaReps: s.deltaReps,
        lockedManual: s.lockedManual,
        methodKey: s.methodKey,
        stages: s.stages,
      );
}

/// Sugestão aberta: método da série, do exercício ou combinação, com os parâmetros escolhidos.
class Suggestion {
  Suggestion(this.scope, this.key, this.params, this.routine, {this.exercise, this.set, this.combined});
  final String scope, key;
  final Map<String, double> params;
  final BuilderRoutine routine;
  final PlanExerciseDraft? exercise;
  final PlanSetDraft? set;
  final List<PlanExerciseDraft>? combined;
}

class CopyState {
  CopyState(this.source);
  final PlanExerciseDraft source;
  final Set<PlanExerciseDraft> targets = {};
}

class MethodModalState {
  MethodModalState({this.scope = 'serie', this.routine, this.exercise, this.set});
  String scope;
  String name = '';
  String? instruction;
  List<CustomStage> stages = [const CustomStage('Etapa 1', 70, 'falha', 0)];
  List<CustomSet> sets = [const CustomSet(100, 0), const CustomSet(90, 2)];
  final BuilderRoutine? routine;
  final PlanExerciseDraft? exercise;
  final PlanSetDraft? set;
  String? error;
  bool saving = false;
}

class PlanBuilderModel {
  PlanBuilderModel({
    required this.catalog,
    this.myDefault,
    Increments? loadIncrements,
    this.customMethods = const [],
    this.baselineMuscleSummary = const [],
  }) : increments = loadIncrements ?? TrainingMethods.defaultIncrements {
    activeRoutine = routines.first;
  }

  List<Exercise> catalog;
  MyDefault? myDefault;
  Increments increments;
  List<TrainingMethodView> customMethods;
  List<MuscleSetSummary> baselineMuscleSummary;

  String? planId;
  String name = '';
  int? workoutsPerWeek;
  final List<BuilderRoutine> routines = [BuilderRoutine()];
  BuilderRoutine? activeRoutine;
  String? _loadedPlanId;
  String? validationError;

  String catalogSearch = '', catalogEquipment = '', catalogMuscle = '', catalogApparatus = '', catalogCategory = '';
  bool catalogOnlyOfficialVideo = false;
  String rightTab = 'exercicios';
  String summaryTab = 'current';

  final Set<PlanExerciseDraft> circuitSelection = {};
  final Set<BuilderRoutine> collapsedRoutines = {};
  final Set<BuilderRoutine> quickReorder = {};
  (BuilderRoutine, PlanExerciseDraft)? similarFor;
  CopyState? copy;
  Suggestion? suggestion;
  MethodModalState? methodModal;

  bool editingDefault = false;
  int defaultSets = 0, defaultMin = 0, defaultMax = 0, defaultRest = 0;
  String? defaultRir;

  Exercise? exerciseById(String id) {
    for (final c in catalog) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// `OnParametersSet`: carrega o plano a editar uma vez (quando muda o alvo). Plano
  /// existente abre com as rotinas recolhidas.
  void load(WorkoutPlan? plan) {
    if (plan != null && plan.id != _loadedPlanId) {
      _loadedPlanId = plan.id;
      planId = plan.id;
      name = plan.name;
      workoutsPerWeek = plan.workoutsPerWeek > 0 ? plan.workoutsPerWeek : null;
      routines
        ..clear()
        ..addAll([
          for (final r in [...plan.routines]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
            BuilderRoutine(
              id: r.id,
              name: r.name,
              notes: r.notes,
              studentTitle: r.studentTitle,
              coverExerciseId: r.coverExerciseId,
              exercises: [
                for (final e in [...r.exercises]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
                  PlanExerciseDraft(
                    id: e.id,
                    exerciseId: e.exerciseId,
                    notes: e.notes,
                    circuitId: e.circuitId,
                    combinationType: e.combinationType,
                    exerciseMethod: e.exerciseMethod,
                    methodParams: e.methodParams,
                    sets: [
                      for (final s in [...e.sets]..sort((a, b) => a.setNumber.compareTo(b.setNumber)))
                        PlanSetDraft(
                          id: s.id,
                          setNumber: s.setNumber,
                          targetReps: s.targetReps,
                          targetLoad: s.targetLoad,
                          setType: s.setType,
                          restSeconds: s.restSeconds,
                          targetDurationSeconds: s.targetDurationSeconds,
                          targetRepsMax: s.targetRepsMax,
                          targetSpeed: s.targetSpeed,
                          targetDistanceMeters: s.targetDistanceMeters,
                          rir: s.rir,
                          factor: s.factor,
                          deltaReps: s.deltaReps,
                          lockedManual: s.lockedManual,
                          methodKey: s.methodKey,
                          stages: [
                            for (final st in s.stages ?? const <PlannedSetStage>[])
                              PlanStageDraft(
                                label: st.label,
                                factor: st.factor,
                                load: st.load,
                                reps: st.reps,
                                pauseSeconds: st.pauseSeconds,
                                lockedManual: st.lockedManual,
                              ),
                          ],
                        ),
                    ],
                  ),
              ],
            ),
        ]);
      activeRoutine = routines.firstOrNull;
      collapsedRoutines
        ..clear()
        ..addAll(routines);
    }
    activeRoutine ??= routines.firstOrNull;
  }

  // ---------- rotinas ----------

  void addSet(PlanExerciseDraft ex) {
    final previous = ex.sets.lastOrNull;
    final set = previous?.copy() ?? PlanSetDraft();
    set.setNumber = ex.sets.length + 1;
    set.setType = previous?.setType ?? 'normal';
    ex.sets.add(set);
  }

  void addRoutine() {
    final routine = BuilderRoutine();
    routines.add(routine);
    activateRoutine(routine);
  }

  /// Só a rotina em edição fica aberta; as outras se recolhem.
  void activateRoutine(BuilderRoutine routine) {
    if (!identical(activeRoutine, routine)) circuitSelection.clear();
    activeRoutine = routine;
    collapsedRoutines
      ..clear()
      ..addAll(routines.where((r) => !identical(r, routine)));
  }

  void toggleRoutine(BuilderRoutine routine) {
    if (!collapsedRoutines.add(routine)) {
      collapsedRoutines.remove(routine);
      activateRoutine(routine);
    }
  }

  void toggleQuickReorder(BuilderRoutine routine) {
    if (!quickReorder.add(routine)) quickReorder.remove(routine);
  }

  static String routineName(BuilderRoutine routine) => routine.name.trim().isEmpty ? 'Rotina sem nome' : routine.name;

  String exerciseName(PlanExerciseDraft exercise) => exerciseById(exercise.exerciseId)?.name ?? 'Exercício';

  void toggleExercise(Exercise exercise) {
    var routine = activeRoutine ?? routines.firstOrNull;
    if (routine == null) {
      routine = BuilderRoutine();
      routines.add(routine);
    }
    final existing = routine.exercises.where((x) => x.exerciseId == exercise.id).firstOrNull;
    if (existing == null) {
      // Com Meu padrão, o exercício já entra no formato do personal (sem carga).
      final added = PlanExerciseDraft(exerciseId: exercise.id);
      if (myDefault != null && ExerciseTracking.hasReps(exercise.trackingType)) {
        added.sets = TrainingMethods.defaultSets(myDefault!);
      }
      routine.exercises.add(added);
    } else {
      final circuitId = existing.circuitId;
      circuitSelection.remove(existing);
      routine.exercises.remove(existing);
      cleanupCircuit(routine, circuitId);
    }
    // Exercício escolhido no catálogo entra numa rotina visível, nunca numa recolhida.
    collapsedRoutines.remove(routine);
    activateRoutine(routine);
  }

  bool isExerciseSelected(String exerciseId) => activeRoutine?.exercises.any((x) => x.exerciseId == exerciseId) == true;

  void removeRoutine(BuilderRoutine routine) {
    routines.remove(routine);
    collapsedRoutines.remove(routine);
    circuitSelection.removeWhere(routine.exercises.contains);
    if (identical(activeRoutine, routine)) activeRoutine = routines.firstOrNull;
  }

  void removeExercise(BuilderRoutine routine, PlanExerciseDraft exercise) {
    final circuitId = exercise.circuitId;
    circuitSelection.remove(exercise);
    routine.exercises.remove(exercise);
    cleanupCircuit(routine, circuitId);
  }

  void removeSet(PlanExerciseDraft ex, PlanSetDraft set) {
    ex.sets.remove(set);
    for (var i = 0; i < ex.sets.length; i++) {
      ex.sets[i].setNumber = i + 1;
    }
  }

  // ---------- ordem ----------

  /// Exercícios soltos e combinados (o combinado se move junto).
  static List<List<PlanExerciseDraft>> exerciseUnits(BuilderRoutine routine) {
    final units = <List<PlanExerciseDraft>>[];
    final grouped = <String>{};
    for (final exercise in routine.exercises) {
      final circuitId = exercise.circuitId;
      if (circuitId == null) {
        units.add([exercise]);
        continue;
      }
      if (grouped.add(circuitId)) units.add(routine.exercises.where((x) => x.circuitId == circuitId).toList());
    }
    return units;
  }

  static void _replace(BuilderRoutine routine, List<List<PlanExerciseDraft>> units) {
    final ordered = [for (final u in units) ...u];
    routine.exercises
      ..clear()
      ..addAll(ordered);
  }

  static void moveUnit(BuilderRoutine routine, int from, int to) {
    final units = exerciseUnits(routine);
    if (to < 0 || to >= units.length || from == to) return;
    final unit = units.removeAt(from);
    units.insert(to, unit);
    _replace(routine, units);
  }

  /// Soltar um exercício arrastado sobre outro: a unidade dele vai para o lugar do alvo.
  static void dropExercise(BuilderRoutine routine, PlanExerciseDraft dragged, PlanExerciseDraft target) {
    if (identical(dragged, target)) return;
    final units = exerciseUnits(routine);
    final source = units.firstWhere((u) => u.contains(dragged));
    final targetUnit = units.firstWhere((u) => u.contains(target));
    if (identical(source, targetUnit)) return;
    final index = units.indexOf(targetUnit);
    units.remove(source);
    units.insert(index, source);
    _replace(routine, units);
  }

  void moveRoutine(BuilderRoutine dragged, BuilderRoutine target) {
    if (identical(dragged, target)) return;
    final index = routines.indexOf(target);
    routines.remove(dragged);
    routines.insert(index, dragged);
  }

  static String positionLabel(int k, int count) => k == 0 ? '1º' : k == count - 1 ? 'Último' : '${k + 1}º';

  // ---------- trocar ----------

  void startSimilar(BuilderRoutine routine, PlanExerciseDraft exercise) {
    activateRoutine(routine);
    final open = similarFor;
    similarFor = open != null && identical(open.$2, exercise) ? null : (routine, exercise);
  }

  List<SimilarExercise> similars(BuilderRoutine routine, Exercise current) =>
      TrainingMethods.similars(current, catalog, {for (final e in routine.exercises) e.exerciseId});

  /// Catálogo da troca completa: fora o que já está na rotina (a mesma rotina não repete).
  List<Exercise> swapCatalog(BuilderRoutine routine, PlanExerciseDraft exercise) => [
        for (final c in catalog)
          if (c.id == exercise.exerciseId || routine.exercises.every((x) => x.exerciseId != c.id)) c,
      ];

  /// Troca só O QUE se executa: séries, métodos, observação e descanso ficam; sai o que o
  /// exercício novo não registra e, se o equipamento mudou, as cargas. A API não muda o
  /// exercício de um item salvo, então o item e as séries voltam a ser novos (sem Id).
  void swapExercise(PlanExerciseDraft exercise, Exercise replacement) {
    final previous = exerciseById(exercise.exerciseId);
    final equipmentChanged = (previous?.equipment ?? '').toLowerCase() != (replacement.equipment ?? '').toLowerCase() ||
        (previous?.equipment == null) != (replacement.equipment == null);
    exercise.id = null;
    exercise.exerciseId = replacement.id;
    final tracking = replacement.trackingType;
    for (final set in exercise.sets) {
      set.id = null;
      if (!ExerciseTracking.hasWeight(tracking) || equipmentChanged) {
        set.targetLoad = null;
        for (final stage in set.stages) {
          stage.load = null;
        }
      }
      if (!ExerciseTracking.hasReps(tracking)) set.targetReps = set.targetRepsMax = null;
      if (!ExerciseTracking.hasDuration(tracking)) set.targetDurationSeconds = null;
      if (!ExerciseTracking.hasSpeed(tracking)) set.targetSpeed = null;
      if (!ExerciseTracking.hasDistance(tracking)) set.targetDistanceMeters = null;
      if (!ExerciseTracking.hasSetMethod(tracking)) {
        set.setType = 'normal';
        set.stages = [];
      }
    }
    similarFor = null;
  }

  // ---------- combinar ----------

  void toggleCircuitSelection(BuilderRoutine routine, PlanExerciseDraft exercise) {
    activateRoutine(routine);
    if (!circuitSelection.add(exercise)) circuitSelection.remove(exercise);
  }

  int circuitSelectionCount(BuilderRoutine routine) => routine.exercises.where(circuitSelection.contains).length;

  void startCombine(BuilderRoutine routine, String? key) {
    if (key == null || key.isEmpty) return;
    final selected = routine.exercises.where(circuitSelection.contains).toList();
    if (selected.length < 2) return;
    suggestion = Suggestion('combo', key, {}, routine, combined: selected);
  }

  void group(BuilderRoutine routine, List<PlanExerciseDraft> selected, String type) {
    final insertion = selected.map(routine.exercises.indexOf).reduce((a, b) => a < b ? a : b);
    final previousCircuits = {for (final x in selected) if (x.circuitId != null) x.circuitId!};
    routine.exercises.removeWhere(selected.contains);
    final circuitId = newGuid();
    for (final exercise in selected) {
      exercise.circuitId = circuitId;
      exercise.combinationType = type;
    }
    routine.exercises.insertAll(insertion, selected);
    for (final previous in previousCircuits) {
      cleanupCircuit(routine, previous);
    }
    circuitSelection.clear();
  }

  static void ungroupCircuit(BuilderRoutine routine, String circuitId) {
    for (final exercise in routine.exercises.where((x) => x.circuitId == circuitId)) {
      exercise.circuitId = null;
      exercise.combinationType = null;
    }
  }

  static void cleanupCircuit(BuilderRoutine routine, String? circuitId) {
    if (circuitId == null) return;
    final remaining = routine.exercises.where((x) => x.circuitId == circuitId).toList();
    if (remaining.length < 2) {
      for (final exercise in remaining) {
        exercise.circuitId = null;
        exercise.combinationType = null;
      }
    }
  }

  // ---------- métodos e sugestão ----------

  TrainingMethodView? customMethod(String? key) => customMethods.where((m) => m.key == key).firstOrNull;

  String? methodInstruction(String? key, {required bool exercise}) {
    if (key == null || key.trim().isEmpty) return null;
    if (key.startsWith('meu:')) return customMethod(key)?.instruction;
    final def = exercise ? TrainingMethods.exerciseMethod(key) : TrainingMethods.setMethod(key);
    return (def?.studentText.trim().isEmpty ?? true) ? null : def!.studentText;
  }

  String? equipmentOf(PlanExerciseDraft ex) => exerciseById(ex.exerciseId)?.equipment;

  /// `true` = abrir o "Criar método".
  bool chooseSetMethod(BuilderRoutine routine, PlanExerciseDraft ex, PlanSetDraft set, String? key) {
    if (key == null || key.isEmpty) return false;
    if (key == '__new') {
      methodModal = MethodModalState(scope: 'serie', routine: routine, exercise: ex, set: set);
      return true;
    }
    if (key.startsWith('meu:')) {
      suggestion = Suggestion('serie', key, {}, routine, exercise: ex, set: set);
      return false;
    }
    final method = TrainingMethods.setMethod(key);
    // Normal, até a falha e AMRAP não preenchem nada: só marcam o método.
    if (method == null || key == 'normal' || key == 'failure' || key == 'amrap') {
      TrainingMethods.markSetMethod(set, key);
      set.stages = [];
      suggestion = null;
      return false;
    }
    suggestion = Suggestion('serie', key, Map.of(TrainingMethods.defaults(method)), routine, exercise: ex, set: set);
    return false;
  }

  /// `true` = abrir o "Criar método".
  bool chooseExerciseMethod(BuilderRoutine routine, PlanExerciseDraft ex, String? key) {
    if (key == null || key.isEmpty) return false;
    if (key == '__new') {
      methodModal = MethodModalState(scope: 'exercicio', routine: routine, exercise: ex);
      return true;
    }
    if (key == 'retas' || key == 'cadencia') {
      TrainingMethods.applyExerciseMethod(ex, key, {}, equipmentOf(ex), increments);
      suggestion = null;
      return false;
    }
    final method = TrainingMethods.exerciseMethod(key);
    suggestion = Suggestion('exercicio', key, method == null ? {} : Map.of(TrainingMethods.defaults(method)), routine,
        exercise: ex);
    return false;
  }

  /// Rótulo, texto e parâmetros do painel "Sugestão Clutch".
  (String label, String text, List<MethodParam> params) suggestionInfo(Suggestion s) {
    if (s.scope == 'combo') {
      final c = TrainingMethods.combination(s.key);
      return (c?.label ?? s.key, c?.studentText ?? '', const []);
    }
    if (s.key.startsWith('meu:')) {
      final m = customMethod(s.key);
      return (m?.name ?? 'Meu método', m?.instruction ?? '', const []);
    }
    final def = s.scope == 'serie' ? TrainingMethods.setMethod(s.key) : TrainingMethods.exerciseMethod(s.key);
    return (def?.label ?? s.key, def?.professionalText ?? '', def?.params ?? const []);
  }

  static PlanExerciseDraft clone(PlanExerciseDraft ex) => PlanExerciseDraft(
        exerciseId: ex.exerciseId,
        circuitId: ex.circuitId,
        combinationType: ex.combinationType,
        exerciseMethod: ex.exerciseMethod,
        methodParams: ex.methodParams,
        sets: [for (final s in ex.sets) s.copy()],
      );

  void _run(Suggestion s, PlanExerciseDraft ex, PlanSetDraft? set) {
    final equipment = equipmentOf(ex);
    if (s.key.startsWith('meu:')) {
      final rule = CustomRule.parse(customMethod(s.key)?.rule);
      if (s.scope == 'serie' && set != null) {
        TrainingMethods.applyCustomSetMethod(set, s.key, rule, equipment, increments);
      } else {
        TrainingMethods.applyCustomExerciseMethod(ex, s.key, rule, equipment, increments);
      }
      return;
    }
    if (s.scope == 'serie' && set != null) {
      TrainingMethods.applySetMethod(ex, set, s.key, s.params, equipment, increments);
    } else {
      TrainingMethods.applyExerciseMethod(ex, s.key, s.params, equipment, increments);
    }
  }

  String preview(Suggestion s) {
    final lines = <String>[];
    final combined = s.combined;
    if (s.scope == 'combo' && combined != null) {
      final clones = combined.map(clone).toList();
      TrainingMethods.combine(clones);
      for (var i = 0; i < clones.length; i++) {
        final rest = i < clones.length - 1 ? '0 s' : '${TrainingMethods.matrix(clones[i])?.restSeconds ?? 0} s (o seu)';
        lines.add('${i + 1}. ${exerciseName(combined[i])} · ${clones[i].sets.where((x) => !x.isWarmup).length} séries · descanso $rest');
      }
      return lines.join('\n');
    }
    final ex = s.exercise!;
    final c = clone(ex);
    _run(s, c, s.set == null ? null : c.sets[ex.sets.indexOf(s.set!)]);
    final matrix = TrainingMethods.matrix(c);
    for (final set in c.sets) {
      if (s.scope == 'serie' && set.setNumber != s.set!.setNumber) continue;
      lines.add('Série ${set.setNumber}  ${rangeText(set.targetReps, set.targetRepsMax)} reps · '
          '${TrainingMethods.loadText(set.targetLoad)} · ${set.restSeconds ?? 0} s${identical(set, matrix) ? '  ← matriz' : ''}');
      for (final stage in set.stages) {
        lines.add('  ↳ ${stagePause(stage.pauseSeconds)}${TrainingMethods.loadText(stage.load)} × ${stage.reps}  (${stage.label})');
      }
    }
    lines.add('O descanso continua o seu.');
    return lines.join('\n');
  }

  void applySuggestion(Suggestion s) {
    final combined = s.combined;
    if (s.scope == 'combo' && combined != null) {
      TrainingMethods.combine(combined);
      group(s.routine, combined, s.key);
    } else {
      _run(s, s.exercise!, s.set);
    }
    suggestion = null;
  }

  void keepValues(Suggestion s) {
    final combined = s.combined;
    if (s.scope == 'combo' && combined != null) {
      group(s.routine, combined, s.key);
    } else if (s.scope == 'serie' && s.set != null) {
      if (s.key.startsWith('meu:')) {
        s.set!
          ..setType = 'normal'
          ..methodKey = s.key;
      } else {
        TrainingMethods.markSetMethod(s.set!, s.key);
      }
    } else if (s.exercise != null) {
      s.exercise!
        ..exerciseMethod = s.key
        ..methodParams = null;
    }
    suggestion = null;
  }

  static String stagePause(int pause) => pause > 0 ? 'pausa $pause s → ' : 'sem pausa → ';

  // ---------- criar método ----------

  String methodPreview(MethodModalState m) {
    final source = m.exercise;
    if (source == null) return '';
    final rule = CustomRule(m.stages, m.sets);
    final c = clone(source);
    final equipment = equipmentOf(source);
    if (m.scope == 'serie') {
      final set = m.set == null ? TrainingMethods.matrix(c) : c.sets[source.sets.indexOf(m.set!)];
      if (set == null) return '';
      TrainingMethods.applyCustomSetMethod(set, 'meu:previa', rule, equipment, increments);
      return set.stages
          .map((s) => '↳ ${stagePause(s.pauseSeconds)}${TrainingMethods.loadText(s.load)} × ${s.reps}')
          .join('\n');
    }
    TrainingMethods.applyCustomExerciseMethod(c, 'meu:previa', rule, equipment, increments);
    return c.sets
        .where((s) => !s.isWarmup)
        .map((s) => 'Série ${s.setNumber}  ${rangeText(s.targetReps, s.targetRepsMax)} reps · ${TrainingMethods.loadText(s.targetLoad)}')
        .join('\n');
  }

  /// Regra do método a gravar: só a parte do escopo escolhido.
  static CustomRule ruleOf(MethodModalState m) =>
      CustomRule(m.scope == 'serie' ? m.stages : const [], m.scope == 'exercicio' ? m.sets : const []);

  /// O método já vale onde ele foi criado.
  void applyCreatedMethod(MethodModalState m, TrainingMethodView created) {
    customMethods = [...customMethods.where((x) => x.key != created.key), created];
    final rule = ruleOf(m);
    final equipment = m.exercise == null ? null : equipmentOf(m.exercise!);
    if (m.scope == 'serie' && m.set != null) {
      TrainingMethods.applyCustomSetMethod(m.set!, created.key, rule, equipment, increments);
    } else if (m.exercise != null) {
      TrainingMethods.applyCustomExerciseMethod(m.exercise!, created.key, rule, equipment, increments);
    }
    methodModal = null;
  }

  // ---------- copiar séries ----------

  void startCopy(PlanExerciseDraft source) => copy = identical(copy?.source, source) ? null : CopyState(source);

  void copySets(BuilderRoutine routine, CopyState state) {
    final slots = CircuitLayout.forItems(routine.exercises, (x) => x.circuitId, (x) => x.sets.length);
    TrainingMethods.copySets(
      state.source,
      [
        for (final target in state.targets)
          CopyTarget(target, equipmentOf(target), !(slots[routine.exercises.indexOf(target)]?.isLast ?? true)),
      ],
      increments,
    );
    copy = null;
  }

  // ---------- meu padrão ----------

  void startEditDefault() {
    final d = myDefault;
    if (d == null) return;
    defaultSets = d.sets;
    defaultMin = d.repsMin;
    defaultMax = d.repsMax;
    defaultRest = d.restSeconds;
    defaultRir = d.rir;
    editingDefault = true;
  }

  MyDefault defaultFromStrip() =>
      MyDefault(defaultSets, defaultMin, defaultMax > defaultMin ? defaultMax : defaultMin, defaultRest, defaultRir);

  // ---------- salvar ----------

  static String rangeText(int? min, int? max) => min == null ? '—' : max != null && max != min ? '$min–$max' : '$min';

  /// Uma linha parcialmente vazia herda campo a campo da anterior. A primeira não tem de
  /// onde herdar e continua sujeita à validação da API.
  static void fillEmptySetsFromPrevious(PlanExerciseDraft exercise) {
    for (var i = 1; i < exercise.sets.length; i++) {
      final p = exercise.sets[i - 1], c = exercise.sets[i];
      c.targetReps ??= p.targetReps;
      c.targetRepsMax ??= p.targetRepsMax;
      c.targetLoad ??= p.targetLoad;
      c.restSeconds ??= p.restSeconds;
      c.targetDurationSeconds ??= p.targetDurationSeconds;
      c.targetSpeed ??= p.targetSpeed;
      c.targetDistanceMeters ??= p.targetDistanceMeters;
    }
  }

  /// Valida e monta o rascunho; nulo = inválido ([validationError] diz por quê).
  PlanDraft? save() {
    validationError = null;
    for (final r in routines) {
      r.exercises.forEach(fillEmptySetsFromPrevious);
    }
    final drafts = [
      for (final r in routines)
        if (r.name.trim().isNotEmpty)
          RoutineInput(
            id: r.id,
            name: r.name,
            notes: r.notes,
            studentTitle: r.studentTitle,
            coverExerciseId: r.coverExerciseId,
            exercises: [
              for (final e in r.exercises)
                if (e.exerciseId.isNotEmpty)
                  RoutineExerciseInput(
                    id: e.id,
                    exerciseId: e.exerciseId,
                    notes: e.notes,
                    circuitId: e.circuitId,
                    combinationType: e.circuitId == null ? null : e.combinationType,
                    exerciseMethod: e.exerciseMethod,
                    methodParams: e.methodParams,
                    sets: [
                      for (final s in e.sets)
                        PlannedSetInput(
                          id: s.id,
                          setNumber: s.setNumber,
                          targetReps: s.targetReps,
                          targetLoad: s.targetLoad,
                          setType: s.setType ?? 'normal',
                          restSeconds: s.restSeconds,
                          targetDurationSeconds: s.targetDurationSeconds,
                          targetRepsMax: s.targetRepsMax,
                          targetSpeed: s.targetSpeed,
                          targetDistanceMeters: s.targetDistanceMeters,
                          rir: s.rir,
                          factor: s.factor,
                          deltaReps: s.deltaReps,
                          lockedManual: s.lockedManual,
                          methodKey: s.methodKey,
                          stages: [
                            for (final st in s.stages)
                              PlannedSetStage(st.label, st.factor, st.load, st.reps, st.pauseSeconds, st.lockedManual),
                          ],
                        ),
                    ],
                  ),
            ],
          ),
    ];
    if (name.trim().isEmpty || drafts.isEmpty || drafts.any((r) => r.exercises.isEmpty)) {
      validationError = 'Dê um nome ao plano e adicione ao menos uma rotina com um exercício.';
      return null;
    }
    final perWeek = workoutsPerWeek;
    if (perWeek != null && (perWeek < 1 || perWeek > 7)) {
      validationError = 'Treinos por semana vai de 1 a 7.';
      return null;
    }
    return PlanDraft(planId, name, drafts, workoutsPerWeek);
  }

  // ---------- catálogo ----------

  static List<String> _distinct(Iterable<String?> values) {
    final seen = <String, String>{};
    for (final v in values) {
      if (v == null || v.trim().isEmpty) continue;
      seen.putIfAbsent(v.toLowerCase(), () => v);
    }
    return seen.values.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  List<String> get equipmentOptions => _distinct(catalog.map((x) => x.equipment));
  List<String> get muscleOptions => _distinct(catalog.map((x) => x.muscleGroup));
  List<String> get apparatusOptions => _distinct(catalog.map((x) => x.apparatus));
  List<String> get categoryOptions => _distinct(catalog.map((x) => x.bodyPart));

  static bool _eq(String? a, String filter) => filter.isEmpty || (a ?? '').toLowerCase() == filter.toLowerCase();

  List<Exercise> get filteredCatalog {
    final search = catalogSearch.trim().isEmpty ? null : catalogSearch;
    return [
      for (final x in catalog)
        if ((search == null || TextKey.fuzzyRank(x.textoDeBusca, search) != null) &&
            _eq(x.equipment, catalogEquipment) &&
            _eq(x.muscleGroup, catalogMuscle) &&
            _eq(x.apparatus, catalogApparatus) &&
            _eq(x.bodyPart, catalogCategory) &&
            (!catalogOnlyOfficialVideo || x.hasOfficialVideo))
          x,
    ];
  }

  // ---------- distribuição muscular ----------

  /// Mesma regra do Desempenho: aquecimento não conta; série com etapas vale 1.
  List<MuscleSetSummary> _summary(Iterable<BuilderRoutine> list) => MuscleVolume.summarize([
        for (final r in list)
          for (final e in r.exercises)
            (exerciseId: e.exerciseId, muscleGroup: null, sets: e.sets.where((s) => !s.isWarmup).length),
      ], catalog);

  List<MuscleSetSummary> get sessionMuscleSummary => _summary(activeRoutine == null ? const [] : [activeRoutine!]);

  List<MuscleSetSummary> get totalMuscleSummary {
    final counts = <String, double>{};
    final keys = <String, String>{};
    void add(String group, double v) {
      final k = group.toLowerCase();
      keys.putIfAbsent(k, () => group);
      counts[k] = (counts[k] ?? 0) + v;
    }

    for (final item in baselineMuscleSummary) {
      add(item.muscleGroup, item.setCount);
    }
    for (final item in _summary(routines)) {
      add(item.muscleGroup, item.setCount);
    }
    final entries = counts.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    return [for (final e in entries) MuscleSetSummary(keys[e.key]!, e.value)];
  }

  /// Capas possíveis da rotina: exercícios com imagem, sem repetir.
  List<Exercise> covers(BuilderRoutine routine) {
    final seen = <String>{};
    return [
      for (final e in routine.exercises)
        if (exerciseById(e.exerciseId) case final ex? when ex.imageUrl != null && seen.add(ex.id)) ex,
    ];
  }

  /// Prévia do título automático (o mesmo que o aluno veria com o campo vazio).
  String autoStudentTitle(BuilderRoutine r) {
    final view = RoutineView(
      id: '',
      name: r.name,
      sortOrder: 0,
      exercises: [
        for (final (i, e) in r.exercises.indexed)
          RoutineExerciseView(
            id: '',
            exerciseId: e.exerciseId,
            exerciseName: exerciseById(e.exerciseId)?.name ?? '',
            muscleGroup: exerciseById(e.exerciseId)?.muscleGroup,
            sortOrder: i,
            trackingType: exerciseById(e.exerciseId)?.trackingType ?? ExerciseTracking.weightReps,
            circuitId: e.circuitId,
            sets: [
              for (final s in e.sets)
                PlannedSet(
                  id: '',
                  setNumber: s.setNumber,
                  targetReps: s.targetReps,
                  targetLoad: s.targetLoad,
                  setType: s.setType ?? 'normal',
                  restSeconds: s.restSeconds,
                  targetDurationSeconds: s.targetDurationSeconds,
                  targetRepsMax: s.targetRepsMax,
                  targetSpeed: s.targetSpeed,
                  targetDistanceMeters: s.targetDistanceMeters,
                  rir: s.rir,
                ),
            ],
          ),
      ],
    );
    return StudentRoutineCard.build(view, catalog, null).title;
  }
}
