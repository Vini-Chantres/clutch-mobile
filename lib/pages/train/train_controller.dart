import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../api/training_api.dart';
import '../../app/format.dart';
import '../../training/achievement_models.dart';
import '../../training/active_workout_state.dart';
import '../../training/circuit_layout.dart';
import '../../training/session_circuits.dart';
import '../../training/training_methods.dart';
import '../../training/training_models.dart';
import '../../training/training_volume.dart';
import '../../training/workout_draft.dart';

/// Confirmação do `ConfirmationService` (título, mensagem, confirmar, cancelar).
typedef ConfirmAsk = Future<bool> Function(String title, String message, {String confirm, String cancel});

/// Um exercício sozinho ou uma combinação inteira (biset, triset, circuito).
class TrainBlock {
  TrainBlock(this.items);
  final List<(DraftExercise, CircuitSlot?)> items;

  CircuitSlot? get slot => items.first.$2;
  String get key => slot?.circuitId ?? items.first.$1.localId;
  Iterable<DraftExercise> get _active => items.map((i) => i.$1).where((e) => !e.skipped);
  int get total => _active.fold(0, (s, e) => s + e.sets.length);
  int get recorded => _active.fold(0, (s, e) => s + e.sets.where((x) => x.recorded).length);
  bool get done => items.every((i) => i.$1.skipped) || (total > 0 && recorded == total);
}

/// Cronômetro de uma série de tempo. [startedAt] fica no futuro durante a preparação.
class SetStopwatch {
  SetStopwatch(this.set, this.startedAt, this.targetSeconds, {required this.goSignaled, required this.targetSignaled});
  final DraftSet set;
  final DateTime startedAt;
  final int? targetSeconds;
  bool goSignaled, targetSignaled;
}

/// Descanso em curso: um só; concluir outra série o substitui.
class ActiveRest {
  const ActiveRest(this.exerciseLocalId, this.sourceSet, this.endAt);
  final String exerciseLocalId;
  final DraftSet sourceSet;
  final DateTime endAt;
}

class RecordMark {
  const RecordMark(this.name, this.text);
  final String name, text;
}

class LastTimeMark {
  const LastTimeMark(this.set, this.at);
  final PerformedSet set;
  final DateTime? at;
}

/// Toda a regra do `Train.razor`, fora do widget: monta o rascunho, registra séries,
/// cuida do descanso e do cronômetro e conduz a conclusão. Nada fala com a API até
/// [submitCompletion] — o treino mora no aparelho ([ActiveWorkoutState]).
class TrainController extends ChangeNotifier {
  TrainController({
    required this.routineId,
    required this.api,
    required this.workout,
    required this.restNotifier,
    required this.haptics,
    required this.confirm,
    required this.navigate,
    required this.currentUserId,
    required this.muted,
    this.beep,
    this.onMutedChanged,
    DateTime Function()? now,
  }) : now = now ?? (() => DateTime.now().toUtc());

  final String routineId;
  final TrainingApi api;
  final ActiveWorkoutState workout;
  final RestNotifier restNotifier;
  final HapticAlert haptics;
  final ConfirmAsk confirm;
  final void Function(String location) navigate;
  final String? currentUserId;
  final DateTime Function() now;

  /// Bipe do alerta (som do sistema); a vibração é separada, como no APP.
  final VoidCallback? beep;
  final ValueChanged<bool>? onMutedChanged;

  WorkoutDraft? draft;
  WorkoutDraft? blockedByOtherWorkout;
  List<Exercise> catalog = const [];
  bool readOnlyBlocked = false;
  String? error;
  bool busy = false;
  bool muted;

  bool finished = false;
  Duration? finalElapsed;
  List<AchievementUnlocked> newAchievements = const [];

  bool showFinishPrompt = false, showRestPrompt = false, showFeedbackPrompt = false;
  bool _pendingPromoteAdded = false, _pendingKeepRestChanges = false;
  int? perceivedEffort;
  String? workoutObservation;

  String? openBlockKey;
  String? scrollToExercise;
  DraftSet? timeMissing;
  SetStopwatch? timing;
  ActiveRest? activeRest;
  final Map<DraftSet, String> recordSets = {};

  // Histórico para pré-preencher, "Última vez" e recordes.
  final Map<String, List<PerformedSet>> _prevByRoutineEx = {}, _prevByExercise = {}, _newerByExercise = {};
  final Map<String, (List<PerformedSet>, DateTime?)> _lastAnyByExercise = {};
  WorkoutSession? lastRoutineSession;
  Map<String, double> _bestBefore = {};
  Map<String, int> _bestRepsBefore = {};
  int? _planSessionsBefore;
  bool _historyLoaded = false;
  bool hasHistory = false;

  Timer? _timer;
  DateTime? _notifiedRestEnd;
  bool _disposed = false;

  static const prepSeconds = 5;

  void _changed() {
    if (_disposed) return;
    _syncRestNotification();
    notifyListeners();
  }

  // ---------- Carga ----------

  Future<void> load() async {
    await workout.ensureLoaded();
    final existing = workout.draft;
    if (existing != null) {
      // Um treino ativo por vez — é o que o rodapé suspenso pressupõe.
      if (existing.routineId != routineId) {
        blockedByOtherWorkout = existing;
        _changed();
        return;
      }
      draft = existing;
    }

    final cat = await api.listExercises();
    if (cat.isSuccess) catalog = cat.value ?? const [];

    final last = await api.getLastSession(routineId);
    lastRoutineSession = last.isSuccess ? last.value : null;
    for (final se in lastRoutineSession?.exercises ?? const <SessionExerciseView>[]) {
      if (se.routineExerciseId != null) _prevByRoutineEx[se.routineExerciseId!] = se.performedSets;
      if (se.exerciseId != null) _prevByExercise[se.exerciseId!] = se.performedSets;
    }

    final lastSets = await api.getLastSetsByExercise(routineId);
    if (lastSets.isSuccess) {
      final routineEndedAt = lastRoutineSession?.endedAt;
      for (final item in lastSets.value ?? const <LastExerciseSets>[]) {
        _lastAnyByExercise[item.exerciseId] = (item.sets, item.performedAt);
        if (routineEndedAt == null || (item.performedAt != null && item.performedAt!.isAfter(routineEndedAt))) {
          _newerByExercise[item.exerciseId] = item.sets;
        }
      }
    }

    if (draft == null) await _startNewDraft();
    _startClock();
    await loadHistory();
    _changed();
  }

  Future<void> _startNewDraft() async {
    final result = await api.getRoutine(routineId);
    if (!result.isSuccess) {
      error = result.error;
      return;
    }
    final routine = result.value!;
    if (routine.isReadOnly) {
      readOnlyBlocked = true;
      error = 'Este treino está disponível somente para leitura.';
      return;
    }
    final ordered = [...routine.exercises]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final d = WorkoutDraft(
      routineId: routine.id,
      routineName: routine.name,
      routineNotes: routine.notes,
      ownerId: routine.ownerId,
      planName: routine.planName,
      startedAt: now(),
      exercises: [
        for (final e in ordered)
          DraftExercise(
            routineExerciseId: e.id,
            catalogExerciseId: e.exerciseId,
            exerciseName: e.exerciseName,
            notes: e.notes,
            trackingType: e.trackingType,
            circuitId: e.circuitId,
            combinationType: e.combinationType,
            exerciseMethod: e.exerciseMethod,
            plannedSets: [...e.sets],
            sets: seedRows(e.id, e.exerciseId, e.sets),
          ),
      ],
    );
    draft = d;
    await workout.start(d);
  }

  /// Semeia as séries pela última vez do exercício (qualquer plano); a carga prescrita fica na frente.
  List<DraftSet> seedRows(String? routineExerciseId, String? exerciseId, [List<PlannedSet>? planned]) {
    List<PerformedSet>? prev;
    if (exerciseId != null) prev = _newerByExercise[exerciseId];
    if (prev == null && routineExerciseId != null) prev = _prevByRoutineEx[routineExerciseId];
    if (prev == null && exerciseId != null) prev = _prevByExercise[exerciseId];

    final rowCount = math.max(1, math.max(prev?.length ?? 0, planned?.length ?? 0));
    return [
      for (var i = 0; i < rowCount; i++)
        () {
          final previous = prev != null && i < prev.length ? prev[i] : null;
          final p = planned != null && i < planned.length ? planned[i] : null;
          return DraftSet(
            weight: p?.targetLoad ?? previous?.usedWeight,
            reps: isOpenEnded(p) ? null : p?.targetReps ?? previous?.performedReps,
            durationSeconds: previous?.executionTimeSeconds ?? p?.targetDurationSeconds,
            speed: previous?.speed ?? p?.targetSpeed,
            distanceMeters: previous?.distanceMeters ?? p?.targetDistanceMeters,
            setType: p?.setType ?? previous?.setType ?? 'normal',
            stages: [
              for (final st in p?.stages ?? const <PlannedSetStage>[])
                DraftStage(label: st.label, weight: st.load, reps: firstNumber(st.reps), pauseSeconds: st.pauseSeconds),
            ],
          );
        }(),
    ];
  }

  // ---------- Relógio ----------

  void _startClock() {
    if (finished) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  /// Um tique por segundo: vence o descanso (alertando uma vez) e sinaliza o cronômetro.
  Future<void> tick() async {
    final t = now();
    final rest = activeRest;
    if (rest != null && !rest.endAt.isAfter(t)) {
      activeRest = null;
      await fireAlert();
    }
    await _signalStopwatch(t);
    _changed();
  }

  /// Som e vibração; silenciado cala os dois.
  Future<void> fireAlert() async {
    if (muted) return;
    try {
      beep?.call();
    } catch (_) {
      // Alerta é conforto, não função.
    }
    await haptics.vibrate();
  }

  Duration get elapsed => finalElapsed ?? workout.elapsed;

  /// Relógio do cabeçalho (`h:mm:ss` / `m:ss`).
  String get clock {
    final s = elapsed;
    String two(int v) => v.toString().padLeft(2, '0');
    final sec = s.inSeconds % 60, min = s.inMinutes % 60;
    return s.inHours >= 1 ? '${s.inHours}:${two(min)}:${two(sec)}' : '${s.inMinutes}:${two(sec)}';
  }

  // ---------- Circuitos e blocos ----------

  List<DraftExercise> circuitMembers(String circuitId) =>
      draft?.exercises.where((e) => e.circuitId == circuitId).toList() ?? [];

  /// Volta concluída = cada exercício que tem aquela série já a registrou.
  int completedRounds(String circuitId, {DraftSet? ignoring}) {
    final members = circuitMembers(circuitId);
    final rounds = members.isEmpty ? 0 : members.map((e) => e.sets.length).reduce(math.max);
    var done = 0;
    while (done < rounds &&
        members.every(
          (e) => e.sets.length <= done || e.sets.where((s) => s.recorded && !identical(s, ignoring)).length > done,
        )) {
      done++;
    }
    return done;
  }

  DraftExercise? _nextInCircuit(String circuitId) {
    final done = completedRounds(circuitId);
    return circuitMembers(circuitId)
        .where((e) => e.sets.length > done && e.sets.where((s) => s.recorded).length <= done)
        .firstOrNull;
  }

  bool isNextInCircuit(CircuitSlot slot, DraftExercise ex) => identical(_nextInCircuit(slot.circuitId), ex);

  List<TrainBlock> blocks() {
    final d = draft;
    if (d == null) return [];
    final slots = CircuitLayout.forItems<DraftExercise>(d.exercises, (x) => x.circuitId, (x) => x.sets.length);
    final out = <TrainBlock>[];
    for (var i = 0; i < d.exercises.length; i++) {
      final slot = slots[i];
      if (slot != null && !slot.isFirst && out.isNotEmpty && out.last.slot?.circuitId == slot.circuitId) {
        out.last.items.add((d.exercises[i], slot));
      } else {
        out.add(TrainBlock([(d.exercises[i], slot)]));
      }
    }
    return out;
  }

  TrainBlock? currentBlock(List<TrainBlock> all) =>
      all.where((b) => b.key == openBlockKey).firstOrNull ?? all.where((b) => !b.done).firstOrNull ?? all.lastOrNull;

  void openBlock(TrainBlock block) {
    openBlockKey = block.key;
    _changed();
  }

  CombinationDef? combinationOf(TrainBlock block) {
    final slot = block.slot;
    if (slot == null) return null;
    return TrainingMethods.combination(
      block.items.first.$1.combinationType ?? TrainingMethods.defaultCombination(slot.count),
    );
  }

  String blockTitle(TrainBlock block) {
    final slot = block.slot;
    if (slot == null) return block.items.first.$1.exerciseName;
    return '${combinationOf(block)?.label ?? slot.title.split(' ').first} ${slot.letter}';
  }

  String roundText(CircuitSlot slot) =>
      'volta ${math.min(completedRounds(slot.circuitId) + 1, slot.rounds)} de ${slot.rounds}';

  String blockSubtitle(TrainBlock block) {
    final slot = block.slot;
    if (slot != null) return '${blockTitle(block)} · ${roundText(slot)}';
    final ex = block.items.first.$1;
    final next = math.min(ex.sets.where((s) => s.recorded).length + 1, math.max(1, ex.sets.length));
    return 'série $next de ${ex.sets.length}';
  }

  int get totalSets => draft?.exercises.fold<int>(0, (s, e) => s + e.sets.length) ?? 0;

  List<String> get routineNoteLines => (draft?.routineNotes ?? '')
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .map((l) => l.replaceFirst(RegExp(r'^[-•*· ]+'), ''))
      .where((l) => l.isNotEmpty)
      .toList();

  List<String> get doneExerciseNames {
    final done = (draft?.exercises ?? const <DraftExercise>[])
        .where((e) => !e.skipped && e.sets.any((s) => s.recorded))
        .toList();
    // OrderBy estável: quem não tem ordem vai para o fim.
    final indexed = [for (var i = 0; i < done.length; i++) (i, done[i])];
    indexed.sort((a, b) {
      final c = (a.$2.executionOrder ?? 1 << 30).compareTo(b.$2.executionOrder ?? 1 << 30);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final x in indexed) x.$2.exerciseName];
  }

  // ---------- Catálogo e detalhes do exercício ----------

  Exercise? catalogOf(DraftExercise ex) =>
      ex.catalogExerciseId == null ? null : catalog.where((c) => c.id == ex.catalogExerciseId).firstOrNull;

  /// Passo do −/+ pelo equipamento. 0 = sem carga (elástico).
  double loadStep(DraftExercise ex) {
    final equipment = catalogOf(ex)?.equipment;
    if (equipment == null) return 1;
    if (equipment.toLowerCase().contains('lástico')) return 0;
    return TrainingMethods.defaultIncrements[equipment] ?? 1;
  }

  bool isBand(DraftExercise ex) => catalogOf(ex)?.equipment?.toLowerCase().contains('lástico') == true;

  String exerciseSubtitle(DraftExercise ex) =>
      [catalogOf(ex)?.muscleGroup, catalogOf(ex)?.equipment].where((x) => x != null && x.trim().isNotEmpty).join(' · ');

  static int recordedCount(DraftExercise ex) => ex.sets.where((s) => s.recorded).length;

  static int restSecondsFor(DraftExercise ex) {
    if (ex.restSecondsOverride != null) return ex.restSecondsOverride!;
    final planned = [...ex.plannedSets]..sort((a, b) => a.setNumber.compareTo(b.setNumber));
    return planned.firstOrNull?.restSeconds ?? 0;
  }

  PlannedSet? plannedFor(DraftExercise ex, int number) =>
      ex.plannedSets.where((p) => p.setNumber == number).firstOrNull;

  // ---------- Séries ----------

  Future<void> addRow(DraftExercise ex) async {
    final last = ex.sets.lastOrNull;
    ex.sets.add(
      last == null
          ? DraftSet()
          : DraftSet(
              weight: last.weight,
              reps: last.reps,
              durationSeconds: last.durationSeconds,
              speed: last.speed,
              distanceMeters: last.distanceMeters,
              setType: last.setType,
            ),
    );
    _changed();
  }

  Future<void> removeRow(DraftExercise ex, DraftSet set) async {
    if (!await confirm('Excluir série', 'Confirma a exclusão desta série do treino?')) return;
    ex.sets.remove(set);
    await _persist();
  }

  Future<void> _persist() async {
    await workout.persist();
    _changed();
  }

  bool isTiming(DraftSet set) => identical(timing?.set, set);

  int elapsedFor(DraftSet set) {
    final extra = isTiming(set) ? math.max(0, now().difference(timing!.startedAt).inSeconds) : 0;
    return (set.durationSeconds ?? 0) + extra;
  }

  int prepRemaining(DraftSet set) {
    if (!isTiming(set)) return 0;
    final ms = timing!.startedAt.difference(now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  Future<void> toggleStopwatch(DraftSet set, int? targetSeconds) async {
    if (isTiming(set)) {
      // Parar acumula: pausar no meio e retomar sem perder o que já correu.
      set.durationSeconds = elapsedFor(set);
      timing = null;
      await _persist();
      return;
    }
    final first = !set.stopwatchStarted;
    if (first) {
      set.durationSeconds = 0;
      set.stopwatchStarted = true;
    }
    timing = SetStopwatch(
      set,
      now().add(Duration(seconds: first ? prepSeconds : 0)),
      targetSeconds,
      goSignaled: !first,
      targetSignaled: targetSeconds == null || targetSeconds <= 0 || (set.durationSeconds ?? 0) >= targetSeconds,
    );
    _changed();
  }

  Future<void> _signalStopwatch(DateTime t) async {
    final sw = timing;
    if (sw == null) return;
    if (!sw.goSignaled && !t.isBefore(sw.startedAt)) {
      sw.goSignaled = true;
      await fireAlert();
    }
    if (!sw.targetSignaled && sw.targetSeconds != null && elapsedFor(sw.set) >= sw.targetSeconds!) {
      sw.targetSignaled = true;
      await fireAlert();
    }
  }

  Future<void> toggleRecorded(DraftExercise ex, DraftSet set, bool recorded) =>
      recorded ? recordSet(ex, set) : unrecordSet(ex, set);

  Future<void> unrecordSet(DraftExercise ex, DraftSet set) async {
    set.recorded = false;
    // Desfazer o registro desfaz o descanso que ele disparou.
    if (identical(activeRest?.sourceSet, set)) activeRest = null;
    await _persist();
  }

  Future<void> recordSet(DraftExercise ex, DraftSet set) async {
    if (isTiming(set)) {
      set.durationSeconds = elapsedFor(set);
      timing = null;
    }
    // Campo vazio nunca vira 0: a meta do personal, senão a última vez; sem nenhum, pede o tempo.
    final number = ex.sets.indexOf(set) + 1;
    final planned = plannedFor(ex, number);
    if (ExerciseTracking.hasDuration(ex.trackingType) && (set.durationSeconds ?? 0) <= 0) {
      final fallback = planned?.targetDurationSeconds ?? lastTime(ex, number - 1)?.set.executionTimeSeconds;
      if (fallback == null || fallback <= 0) {
        timeMissing = set;
        set.recorded = false;
        _changed();
        return;
      }
      set.durationSeconds = fallback;
    }
    if (ExerciseTracking.hasReps(ex.trackingType) &&
        (set.reps ?? 0) <= 0 &&
        !isOpenEnded(planned) &&
        (planned?.targetReps ?? 0) > 0) {
      set.reps = planned!.targetReps;
    }
    timeMissing = null;

    set.recorded = true;
    final record = recordText(ex, set);
    if (record != null) {
      recordSets[set] = record;
      await haptics.vibrate();
    }
    _inheritLoad(ex, set);
    ex.executionOrder ??= (draft?.exercises.map((x) => x.executionOrder ?? 0).fold<int>(0, math.max) ?? 0) + 1;

    // Bloco reaberto que acabou de fechar: segue para o próximo pendente.
    final key = openBlockKey;
    if (key != null && blocks().where((b) => b.key == key).firstOrNull?.done == true) openBlockKey = null;

    // Bi-set e circuito: a tela vai sozinha para o exercício que deve a próxima.
    final circuit = ex.circuitId;
    if (circuit != null) scrollToExercise = _nextInCircuit(circuit)?.localId;

    await workout.persist();
    _startRest(ex, set);
    _changed();
  }

  void _startRest(DraftExercise ex, DraftSet set) {
    var setNumber = ex.sets.indexOf(set) + 1;
    var restExercise = ex;
    final circuitId = ex.circuitId;
    if (circuitId != null) {
      // Circuito: o descanso só vem quando esta série fecha a volta.
      final done = completedRounds(circuitId);
      if (done <= completedRounds(circuitId, ignoring: set)) {
        activeRest = null;
        return;
      }
      restExercise = circuitMembers(circuitId).last;
      setNumber = done;
    }
    final restSeconds = restExercise.restSecondsOverride ?? plannedFor(restExercise, setNumber)?.restSeconds;
    activeRest = null;
    if (restSeconds == null || restSeconds <= 0) return;
    activeRest = ActiveRest(ex.localId, set, now().add(Duration(seconds: restSeconds)));
  }

  int? restRemaining() {
    final rest = activeRest;
    if (rest == null) return null;
    final ms = rest.endAt.difference(now()).inMilliseconds;
    final remaining = (ms / 1000).ceil();
    return remaining > 0 ? remaining : null;
  }

  void skipRest() {
    activeRest = null;
    _changed();
  }

  /// Negativo encurta; se passar do fim, o próximo tique encerra com o alerta.
  void addRest(int seconds) {
    final rest = activeRest;
    if (rest != null) {
      activeRest = ActiveRest(rest.exerciseLocalId, rest.sourceSet, rest.endAt.add(Duration(seconds: seconds)));
    }
    _changed();
  }

  String get activeRestExerciseName =>
      draft?.exercises.where((x) => x.localId == activeRest?.exerciseLocalId).firstOrNull?.exerciseName ?? 'Exercício';

  Future<void> changeRestSeconds(DraftExercise ex, String? value) async {
    final seconds = int.tryParse((value ?? '').trim());
    if (seconds == null || seconds < 0 || seconds > 86400) return;
    ex.restSecondsOverride = seconds;
    await _persist();
  }

  Future<void> resetRestSeconds(DraftExercise ex) async {
    ex.restSecondsOverride = null;
    await _persist();
  }

  void toggleMuted() {
    muted = !muted;
    onMutedChanged?.call(muted);
    _changed();
  }

  Future<void> startPause(DraftExercise ex, DraftSet set, int seconds) async {
    activeRest = ActiveRest(ex.localId, set, now().add(Duration(seconds: seconds)));
    _changed();
  }

  /// A próxima série herda a carga feita só se a prescrição das duas é igual.
  static void _inheritLoad(DraftExercise ex, DraftSet set) {
    final index = ex.sets.indexOf(set);
    if (index < 0 || index + 1 >= ex.sets.length || set.weight == null) return;
    final next = ex.sets[index + 1];
    if (next.recorded) return;
    final planned = ex.plannedSets.where((p) => p.setNumber == index + 1).firstOrNull?.targetLoad;
    final plannedNext = ex.plannedSets.where((p) => p.setNumber == index + 2).firstOrNull?.targetLoad;
    if (planned == plannedNext) next.weight = set.weight;
  }

  Future<void> stepWeight(DraftSet set, double delta) async {
    set.weight = math.max(0, (set.weight ?? 0) + delta);
    await _persist();
  }

  /// Aceita vírgula e ponto; vazio limpa.
  Future<void> setWeight(DraftSet set, String? text) async {
    final v = _parseDecimal(text);
    if (v.$1) set.weight = v.$2;
    await _persist();
  }

  Future<void> stepReps(DraftSet set, int delta) async {
    set.reps = math.max(0, (set.reps ?? 0) + delta);
    await _persist();
  }

  Future<void> setReps(DraftSet set, String? text) async {
    final v = _parseInt(text);
    if (v.$1) set.reps = v.$2;
    await _persist();
  }

  Future<void> setStageWeight(DraftStage stage, String? text) async {
    final v = _parseDecimal(text);
    if (v.$1) stage.weight = v.$2;
    await _persist();
  }

  Future<void> setStageReps(DraftStage stage, String? text) async {
    final v = _parseInt(text);
    if (v.$1) stage.reps = v.$2;
    await _persist();
  }

  Future<void> setDuration(DraftSet set, {int? minutes, int? seconds}) async {
    if (minutes != null) set.durationMinutes = minutes;
    if (seconds != null) set.durationRemainderSeconds = seconds;
    await _persist();
  }

  Future<void> setSpeed(DraftSet set, String? text) async {
    final v = _parseDecimal(text);
    if (v.$1 && (v.$2 == null || v.$2! <= 999.9)) set.speed = v.$2;
    await _persist();
  }

  /// Metros inteiros, até 100 km (o teto da API); vazio limpa, inválido não mexe.
  Future<void> setDistance(DraftSet set, String? text) async {
    final t = text?.trim() ?? '';
    final v = int.tryParse(t);
    if (t.isEmpty) {
      set.distanceMeters = null;
    } else if (v != null && v >= 0 && v <= 100000) {
      set.distanceMeters = v;
    }
    await _persist();
  }

  /// (aplicar?, valor): vazio limpa; inválido ou negativo não mexe.
  static (bool, double?) _parseDecimal(String? text) {
    if (text == null || text.trim().isEmpty) return (true, null);
    final v = double.tryParse(text.trim().replaceAll(',', '.'));
    return v != null && v >= 0 ? (true, v) : (false, null);
  }

  static (bool, int?) _parseInt(String? text) {
    if (text == null || text.trim().isEmpty) return (true, null);
    final v = int.tryParse(text.trim());
    return v != null && v >= 0 ? (true, v) : (false, null);
  }

  // ---------- Ações do exercício ----------

  static const bandLevels = [('leve', 'Leve'), ('medio', 'Médio'), ('forte', 'Forte')];

  Future<void> setExerciseMethod(DraftExercise ex, String? key) async {
    ex.exerciseMethod = key == null || key == 'retas' ? null : key;
    await _persist();
  }

  Future<void> setSetMethod(DraftSet set, String? key) async {
    if (TrainingMethods.setMethod(key) == null) return;
    set.setType = key!;
    await _persist();
  }

  Future<void> setBand(DraftSet set, String value) async {
    set.band = set.band == value ? null : value;
    await _persist();
  }

  /// Pular vale só para hoje: as séries voltam a "a marcar" e o personal vê o pulo.
  Future<void> toggleSkip(DraftExercise ex) async {
    ex.skipped = !ex.skipped;
    if (ex.skipped) {
      for (final s in ex.sets) {
        s.recorded = false;
      }
      if (activeRest?.exerciseLocalId == ex.localId) activeRest = null;
      if (timing != null && ex.sets.contains(timing!.set)) timing = null;
    }
    await _persist();
  }

  Future<void> revertSwap(DraftExercise ex) async {
    final original = ex.original;
    if (original == null) return;
    ex.routineExerciseId = original.routineExerciseId;
    ex.catalogExerciseId = original.catalogExerciseId;
    ex.exerciseId = original.routineExerciseId == null ? original.catalogExerciseId : null;
    ex.exerciseName = original.exerciseName;
    ex.trackingType = original.trackingType;
    ex.original = null;
    for (var i = 0; i < ex.sets.length; i++) {
      final s = ex.sets[i];
      s.recorded = false;
      _fitToTracking(s, original.trackingType);
      s.weight ??= plannedFor(ex, i + 1)?.targetLoad;
    }
    if (activeRest?.exerciseLocalId == ex.localId) activeRest = null;
    await _persist();
  }

  /// Troca no lugar: só muda o que se executa; séries, cargas, métodos e descanso ficam.
  Future<void> swapExercise(DraftExercise target, Exercise replacement) async {
    target.original ??= DraftOriginal(
      routineExerciseId: target.routineExerciseId,
      catalogExerciseId: target.catalogExerciseId,
      exerciseName: target.exerciseName,
      trackingType: target.trackingType,
    );
    final before = catalogOf(target)?.equipment;
    final after = replacement.equipment;
    final equipmentChanged = before != null && after != null && before.toLowerCase() != after.toLowerCase();
    target.skipped = false;
    target.routineExerciseId = null;
    target.exerciseId = replacement.id;
    target.exerciseName = replacement.name;
    target.catalogExerciseId = replacement.id;
    target.trackingType = replacement.trackingType;
    if (target.sets.isEmpty) target.sets = seedRows(null, replacement.id);
    for (final s in target.sets) {
      s.recorded = false;
      _fitToTracking(s, replacement.trackingType);
      if (equipmentChanged) s.weight = null;
    }
    if (timing != null && target.sets.contains(timing!.set)) timing = null;
    if (activeRest?.exerciseLocalId == target.localId) activeRest = null;
    await _persist();
  }

  static void _fitToTracking(DraftSet s, String? tracking) {
    if (!ExerciseTracking.hasWeight(tracking)) s.weight = null;
    if (!ExerciseTracking.hasReps(tracking)) s.reps = null;
    if (!ExerciseTracking.hasDuration(tracking)) s.durationSeconds = null;
    if (!ExerciseTracking.hasSpeed(tracking)) s.speed = null;
    if (!ExerciseTracking.hasDistance(tracking)) s.distanceMeters = null;
    if (!ExerciseTracking.hasSetMethod(tracking)) s.setType = 'normal';
  }

  /// Acrescenta (sem alvo) ou troca o exercício escolhido no seletor.
  Future<void> chooseExercise(Exercise exercise, {DraftExercise? swapTarget}) async {
    final d = draft;
    if (d == null) return;
    if (swapTarget != null) {
      await swapExercise(swapTarget, exercise);
      return;
    }
    d.exercises.add(
      DraftExercise(
        exerciseId: exercise.id,
        catalogExerciseId: exercise.id,
        exerciseName: exercise.name,
        trackingType: exercise.trackingType,
        sets: seedRows(null, exercise.id),
      ),
    );
    await _persist();
  }

  Future<void> removeExercise(DraftExercise ex) async {
    draft?.exercises.remove(ex);
    if (activeRest?.exerciseLocalId == ex.localId) activeRest = null;
    await _persist();
  }

  Future<void> joinCircuit(DraftExercise anchor, DraftExercise other) async {
    final d = draft;
    if (d == null) return;
    openBlockKey = SessionCircuits.join(d.exercises, anchor, other);
    await _persist();
  }

  Future<void> undoCircuit(DraftExercise ex) async {
    final d = draft;
    if (d == null) return;
    SessionCircuits.split(d.exercises, ex);
    openBlockKey = ex.localId;
    await _persist();
  }

  // ---------- Conclusão ----------

  Future<void> tryComplete() async {
    final d = draft;
    if (d == null) return;
    // Menos da metade das séries: pergunta antes. Pulados não contam.
    final planned = d.exercises.where((e) => !e.skipped).fold<int>(0, (s, e) => s + e.sets.length);
    final missing = planned - d.recordedSetCount;
    if (d.hasAnyRecordedSet &&
        d.recordedSetCount * 2 < planned &&
        !await confirm(
          'Concluir treino',
          'Faltam $missing ${missing == 1 ? 'série' : 'séries'}. Concluir assim mesmo?',
          confirm: 'Concluir',
          cancel: 'Continuar treino',
        )) {
      return;
    }
    if (d.hasAdHoc || prescriptionChanges().isNotEmpty) {
      showFinishPrompt = true;
      _changed();
      return;
    }
    await finish(false);
  }

  List<RoutineExercisePrescriptionChange> prescriptionChanges() =>
      draft?.exercises.map(prescriptionChange).whereType<RoutineExercisePrescriptionChange>().toList() ?? [];

  /// Séries do item como devem ficar no plano, ou nulo se nada mudou.
  static RoutineExercisePrescriptionChange? prescriptionChange(DraftExercise ex) {
    final id = ex.routineExerciseId;
    if (id == null || ex.skipped || ex.plannedSets.isEmpty) return null;
    final planned = [...ex.plannedSets]..sort((a, b) => a.setNumber.compareTo(b.setNumber));
    final rows = <DraftSet>[
      for (var i = 0; i < ex.sets.length; i++)
        if (i < planned.length || ex.sets[i].recorded) ex.sets[i],
    ];
    final sets = [
      for (var i = 0; i < rows.length; i++)
        () {
          final p = i < planned.length ? planned[i] : planned.last;
          final row = rows[i];
          final keepReps = p.targetReps == null || p.targetRepsMax != null || isOpenEnded(p);
          return PrescribedSetInput(
            keepReps ? p.targetReps : row.reps ?? p.targetReps,
            p.targetLoad == null ? null : row.weight ?? p.targetLoad,
            p.targetDurationSeconds == null ? null : row.durationSeconds ?? p.targetDurationSeconds,
            p.targetSpeed == null ? null : row.speed ?? p.targetSpeed,
            p.targetDistanceMeters == null ? null : row.distanceMeters ?? p.targetDistanceMeters,
          );
        }(),
    ];
    if (sets.isEmpty) return null;
    var unchanged = sets.length == planned.length;
    for (var i = 0; unchanged && i < sets.length; i++) {
      final a = sets[i], b = planned[i];
      unchanged =
          a.targetReps == b.targetReps &&
          a.targetLoad == b.targetLoad &&
          a.targetDurationSeconds == b.targetDurationSeconds &&
          a.targetSpeed == b.targetSpeed &&
          a.targetDistanceMeters == b.targetDistanceMeters;
    }
    return unchanged ? null : RoutineExercisePrescriptionChange(id, sets);
  }

  bool get _hasRestChanges =>
      draft?.exercises.any((x) => x.routineExerciseId != null && x.restSecondsOverride != null) == true;

  Future<void> finish(bool promote, [bool? keepRestChanges]) async {
    final d = draft;
    if (d == null) return;
    error = null;
    if (!d.hasAnyRecordedSet) {
      error = 'Registre ao menos uma série para concluir o treino.';
      showFinishPrompt = false;
      showRestPrompt = false;
      showFeedbackPrompt = true;
      _changed();
      return;
    }
    if (_hasRestChanges && keepRestChanges == null) {
      _pendingPromoteAdded = promote;
      showFinishPrompt = false;
      showRestPrompt = true;
      _changed();
      return;
    }
    _pendingPromoteAdded = promote;
    _pendingKeepRestChanges = keepRestChanges == true;
    showFinishPrompt = false;
    showRestPrompt = false;
    showFeedbackPrompt = true;
    _changed();
    await loadHistory();
    _changed();
  }

  /// Resposta do "Descansos alterados": mantém a escolha de levar o resto para a rotina.
  Future<void> finishPending({required bool keepRestChanges}) => finish(_pendingPromoteAdded, keepRestChanges);

  void closePrompts() {
    showFinishPrompt = false;
    showRestPrompt = false;
    showFeedbackPrompt = false;
    _changed();
  }

  void setEffort(int effort) {
    perceivedEffort = effort;
    _changed();
  }

  Future<void> submitCompletion() async {
    final d = draft;
    if (d == null || perceivedEffort == null) return;
    busy = true;
    error = null;
    _changed();

    var request = workout.toRequest(
      _pendingPromoteAdded,
      perceivedEffort: perceivedEffort,
      observation: workoutObservation,
    )!;
    if (_pendingPromoteAdded) request = request.copyWith(prescriptionChanges: prescriptionChanges());
    if (_pendingKeepRestChanges) {
      request = request.copyWith(
        restChanges: [
          for (final x in d.exercises)
            if (x.routineExerciseId != null && x.restSecondsOverride != null)
              RoutineExerciseRestChange(x.routineExerciseId!, x.restSecondsOverride!),
        ],
      );
    }
    final result = await api.createCompletedSession(request);
    busy = false;
    if (!result.isSuccess) {
      error = result.error;
      _changed();
      return;
    }
    finalElapsed = workout.elapsed;
    // Só apaga o rascunho depois que o servidor confirmou o registro.
    await workout.discard();
    finished = true;
    showFinishPrompt = showRestPrompt = showFeedbackPrompt = false;
    activeRest = null;
    timing = null;
    _timer?.cancel();
    _timer = null;
    // Personal conduzindo o treino do aluno: salvo, volta direto ao início.
    if (d.ownerId != null && d.ownerId != currentUserId) {
      _changed();
      navigate('/inicio');
      return;
    }
    newAchievements = result.value?.newAchievements ?? const [];
    _changed();
  }

  Future<void> discard() async {
    if (!await confirm(
      'Descartar treino',
      'Confirma o descarte deste treino? Todas as séries registradas nesta sessão serão perdidas.',
    )) {
      return;
    }
    await workout.discard();
    _timer?.cancel();
    _timer = null;
    navigate('/treinos');
  }

  // ---------- Histórico, recordes e fim do treino ----------

  Future<void> loadHistory() async {
    final d = draft;
    if (_historyLoaded || d == null) return;
    _historyLoaded = true;
    final owner = d.ownerId != null && d.ownerId != currentUserId ? d.ownerId : null;
    final result = await api.getProgressionByRoutine(studentId: owner);
    if (!result.isSuccess) return;
    final byExercise = <String, List<ExerciseProgressionPoint>>{};
    for (final r in result.value!) {
      for (final p in r.exercises) {
        if (p.points.isEmpty) continue;
        (byExercise[p.exerciseId] ??= []).addAll(p.points);
      }
    }
    hasHistory = byExercise.isNotEmpty;
    _bestBefore = byExercise.map((k, v) => MapEntry(k, v.map((x) => x.estimatedOneRm).reduce(math.max)));
    _bestRepsBefore = byExercise.map((k, v) => MapEntry(k, v.map((x) => x.maxReps).reduce(math.max)));
    final plan = d.planName;
    if (plan != null) {
      _planSessionsBefore = result.value!.where((r) => r.planName == plan).fold<int>(0, (s, r) => s + r.sessionCount);
    }
  }

  int? get planOrdinal => _planSessionsBefore == null ? null : _planSessionsBefore! + 1;

  /// A mesma série na última sessão da rotina; sem ela, na última vez do exercício.
  LastTimeMark? lastTime(DraftExercise ex, int index) {
    List<PerformedSet>? sets;
    DateTime? at;
    final re = ex.routineExerciseId;
    final id = ex.catalogExerciseId;
    if (re != null && _prevByRoutineEx.containsKey(re)) {
      sets = _prevByRoutineEx[re];
      at = lastRoutineSession?.endedAt;
    } else if (id != null && _lastAnyByExercise.containsKey(id)) {
      (sets, at) = _lastAnyByExercise[id]!;
    }
    if (sets == null || sets.isEmpty) return null;
    return LastTimeMark(index >= 0 && index < sets.length ? sets[index] : sets.last, at);
  }

  static String? mark(double? weight, int? reps, int? seconds, bool hasWeight, bool hasDuration) {
    if (hasDuration) return (seconds ?? 0) > 0 ? TrainingFormat.duration(seconds!) : null;
    if (hasWeight && (weight ?? 0) > 0 && (reps ?? 0) > 0) return '${formatDecimalPt(weight!)} kg × $reps';
    if ((reps ?? 0) > 0) return '$reps reps';
    return null;
  }

  Future<void> copyLast(DraftSet set, PerformedSet last) async {
    set.weight = last.usedWeight ?? set.weight;
    set.reps = last.performedReps ?? set.reps;
    set.durationSeconds = last.executionTimeSeconds ?? set.durationSeconds;
    await _persist();
  }

  static double epley(double weight, int reps) => reps <= 1 ? weight : weight * (1 + reps / 30);

  /// A série marcada supera a melhor marca do exercício? Devolve a marca para o selo.
  String? recordText(DraftExercise ex, DraftSet set) {
    final id = ex.catalogExerciseId;
    if (id == null || TrainingVolume.isWarmup(set.setType)) return null;
    final others = ex.sets
        .where((s) => s.recorded && !identical(s, set) && !TrainingVolume.isWarmup(s.setType))
        .toList();
    if (ExerciseTracking.hasWeight(ex.trackingType) && (set.weight ?? 0) > 0 && (set.reps ?? 0) > 0) {
      final before = _bestBefore[id];
      if (before == null || before <= 0) return null;
      final best = others
          .where((s) => (s.weight ?? 0) > 0 && (s.reps ?? 0) > 0)
          .map((s) => epley(s.weight!, s.reps!))
          .fold<double>(before, math.max);
      return epley(set.weight!, set.reps!) > math.max(best, before)
          ? mark(set.weight, set.reps, null, true, false)
          : null;
    }
    if (ExerciseTracking.hasReps(ex.trackingType) && (set.weight ?? 0) <= 0 && (set.reps ?? 0) > 0) {
      final before = _bestRepsBefore[id];
      if (before == null || before <= 0) return null;
      final best = math.max(before, others.map((s) => s.reps ?? 0).fold<int>(0, math.max));
      return set.reps! > best ? '${set.reps} reps' : null;
    }
    return null;
  }

  /// Séries que contam: aquecimento não; etapas não somam; cardio não.
  int get workSetCount => (draft?.exercises ?? const <DraftExercise>[])
      .where((e) => !e.skipped && e.trackingType != ExerciseTracking.durationSpeed)
      .fold(0, (s, e) => s + e.sets.where((x) => x.recorded && !TrainingVolume.isWarmup(x.setType)).length);

  /// Tonelagem: Σ carga × reps da série e das etapas.
  double get tonnage => (draft?.exercises ?? const <DraftExercise>[])
      .where((e) => !e.skipped)
      .expand((e) => e.sets.where((s) => s.recorded))
      .fold(
        0.0,
        (s, x) =>
            s +
            (x.weight ?? 0) * (x.reps ?? 0) +
            x.stages.fold<double>(0, (a, st) => a + (st.weight ?? 0) * (st.reps ?? 0)),
      );

  static const _equivalenceItems = [
    ('uma moto', 'motos', 200.0),
    ('um piano de cauda', 'pianos de cauda', 450.0),
    ('uma vaca', 'vacas', 600.0),
    ('um carro popular', 'carros populares', 1000.0),
    ('um hipopótamo', 'hipopótamos', 1500.0),
    ('um rinoceronte', 'rinocerontes', 2300.0),
    ('um elefante', 'elefantes', 4000.0),
  ];

  /// O maior item que cabe; a partir de 1,75× vira "N itens". Abaixo de 100 kg, nada.
  static String? equivalence(double kg) {
    if (kg < 100) return null;
    final fit = _equivalenceItems.where((i) => i.$3 <= kg).lastOrNull;
    if (fit == null) return null;
    final times = kg / fit.$3;
    return times >= 1.75 ? '${roundHalfAway(times).toStringAsFixed(0)} ${fit.$2}' : fit.$1;
  }

  /// Recordes de hoje; no primeiro treino da vida, as 3 melhores séries com carga.
  List<RecordMark> records() {
    final d = draft;
    if (d == null) return const [];
    if (!hasHistory) {
      final bests = <(DraftExercise, DraftSet)>[];
      for (final e in d.exercises.where((e) => !e.skipped && ExerciseTracking.hasWeight(e.trackingType))) {
        final candidates = e.sets
            .where((s) => s.recorded && !TrainingVolume.isWarmup(s.setType) && (s.weight ?? 0) > 0 && (s.reps ?? 0) > 0)
            .toList();
        if (candidates.isEmpty) continue;
        candidates.sort((a, b) => epley(b.weight!, b.reps!).compareTo(epley(a.weight!, a.reps!)));
        bests.add((e, candidates.first));
      }
      bests.sort((a, b) => epley(b.$2.weight!, b.$2.reps!).compareTo(epley(a.$2.weight!, a.$2.reps!)));
      return [
        for (final x in bests.take(3)) RecordMark(x.$1.exerciseName, mark(x.$2.weight, x.$2.reps, null, true, false)!),
      ];
    }
    return [
      for (final e in d.exercises.where((e) => !e.skipped))
        if (e.sets.where((s) => s.recorded && recordSets.containsKey(s)).lastOrNull case final s?)
          RecordMark(e.exerciseName, recordSets[s]!),
    ];
  }

  /// Volume de hoje contra a última vez desta rotina ("+8%", "10/11").
  (String, String)? volumeVsLast() {
    final last = lastRoutineSession;
    if (last == null) return null;
    final before = last.exercises
        .expand((e) => e.performedSets)
        .where((ps) => !TrainingVolume.isWarmup(ps.setType))
        .fold<double>(0, (s, ps) => s + (ps.usedWeight ?? 0) * (ps.performedReps ?? 0));
    final today = tonnage;
    if (before <= 0 || today <= 0) return null;
    final pct = roundHalfAway((today / before - 1) * 100).toInt();
    final when = last.endedAt ?? last.startedAt;
    return ('${pct >= 0 ? '+' : '−'}${pct.abs()}%', when == null ? '' : fmtDayMonth(when));
  }

  /// O que muda para o personal: trocas do dia, pulados e a ordem real.
  List<String> changesForTrainer() {
    final d = draft;
    if (d == null) return const [];
    final lines = <String>[
      for (final e in d.exercises.where((e) => e.original != null))
        'Troca: ${e.original!.exerciseName} → ${e.exerciseName}',
      for (final e in d.exercises.where((e) => e.skipped)) 'Pulado: ${e.exerciseName}',
    ];
    final started = d.exercises.where((e) => e.executionOrder != null).toList();
    final order = started.map((e) => e.executionOrder!).toList();
    var outOfOrder = false;
    for (var i = 1; i < order.length; i++) {
      if (order[i] < order[i - 1]) outOfOrder = true;
    }
    if (outOfOrder) {
      final sorted = [...started]..sort((a, b) => a.executionOrder!.compareTo(b.executionOrder!));
      lines.add('Ordem: ${sorted.map((e) => e.exerciseName).join(' → ')}');
    }
    return lines;
  }

  static String effortZone(int effort) => effort <= 2
      ? 'leve'
      : effort <= 4
      ? 'moderado'
      : effort <= 6
      ? 'difícil'
      : effort <= 8
      ? 'muito difícil'
      : 'máximo';

  /// Grupos do cartão de compartilhar: até 5, do maior para o menor.
  List<(String, String)> shareGroups() {
    final d = draft;
    if (d == null) return const [];
    final items = d.exercises
        .where((e) => !e.skipped && e.catalogExerciseId != null)
        .map(
          (e) => VolumeItem(
            e.catalogExerciseId!,
            e.exerciseName,
            null,
            e.sets.where((s) => s.recorded && !TrainingVolume.isWarmup(s.setType)).length.toDouble(),
          ),
        );
    final groups =
        TrainingVolume.compute(
            items,
            catalog,
            1,
          ).byGroup.entries.where((g) => g.value > 0 && g.key != TrainingVolume.otherGroup).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final g in groups.take(5)) (g.key, '${formatDecimalPt(g.value, 1)} ${g.value == 1 ? 'série' : 'séries'}'),
    ];
  }

  // ---------- Aviso nativo ----------

  void _syncRestNotification() {
    // Silenciado vale para o aviso inteiro.
    final restEnd = muted ? null : activeRest?.endAt;
    if (restEnd == _notifiedRestEnd) return;
    _notifiedRestEnd = restEnd;
    restNotifier.setRestEnd(restEnd, activeRestExerciseName);
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    // Saiu da tela do treino: o descanso deixa de existir, o aviso também.
    restNotifier.setRestEnd(null, '');
    super.dispose();
  }

  // ---------- Utilitários ----------

  static bool isOpenEnded(PlannedSet? p) => p?.setType == 'failure' || p?.setType == 'amrap';

  /// As reps da etapa vêm como texto ("6", "~4", "3-5"): fica o primeiro número.
  static int? firstNumber(String? text) {
    final m = RegExp(r'\d+').firstMatch(text ?? '');
    return m == null ? null : int.tryParse(m.group(0)!);
  }

  static String? rirText(String? rir) {
    if (rir == null || rir.trim().isEmpty) return null;
    final r = rir.trim();
    return r == '0' ? 'RIR 0 · até a falha' : 'RIR $r · deixe $r na reserva';
  }

  static String setSummary(DraftSet set, bool hasWeight, bool hasReps, bool hasDuration) {
    final parts = <String>[];
    if (hasWeight && set.weight != null) parts.add('${formatDecimalPt(set.weight!)} kg');
    if (hasReps && set.reps != null) parts.add(parts.isNotEmpty ? '× ${set.reps}' : '${set.reps} reps');
    if (hasDuration && set.durationSeconds != null) parts.add(TrainingFormat.duration(set.durationSeconds!));
    final band = set.band;
    if (band != null) {
      final text = bandLevels.where((b) => b.$1 == band).firstOrNull?.$2 ?? band;
      parts.insert(0, 'elástico ${text.toLowerCase()}');
    }
    final stages = set.stages.where((st) => st.weight != null || (st.reps ?? 0) > 0).length;
    if (stages > 0) parts.add('+ $stages ${stages == 1 ? 'etapa' : 'etapas'}');
    return parts.isEmpty ? 'feita' : parts.join(' ');
  }

  static double pct(int value, int total) => total <= 0 ? 0 : (value / total).clamp(0, 1).toDouble();
}

/// `ToString("N0", pt-BR)`: inteiro arredondado com ponto de milhar.
String formatN0(double v) {
  final digits = roundHalfAway(v).abs().toStringAsFixed(0);
  final buf = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return buf.toString();
}
