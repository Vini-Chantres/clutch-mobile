import 'package:material_ui/material_ui.dart';

import 'training_models.dart';
import 'workout_draft.dart';

/// `ActiveWorkoutState.cs`: o treino em andamento, compartilhado entre a tela de treino e
/// o rodapé suspenso. Mora fora da tela porque o rodapé precisa do tempo e do nome mesmo
/// com a tela de treino desmontada.
class ActiveWorkoutState extends ChangeNotifier {
  ActiveWorkoutState(this._store);

  final WorkoutDraftStore _store;
  bool _loaded = false;

  WorkoutDraft? _draft;
  WorkoutDraft? get draft => _draft;

  bool get hasActiveWorkout => _draft != null;

  /// Lê o rascunho do aparelho na primeira vez. Idempotente: o rodapé e a tela de treino
  /// chamam sem coordenar entre si.
  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    _draft = await _store.load();
    if (_draft != null) notifyListeners();
  }

  Future<void> start(WorkoutDraft draft) async {
    _loaded = true;
    _draft = draft;
    await _store.save(draft);
    notifyListeners();
  }

  /// Persiste a mudança feita no rascunho (série registrada, exercício adicionado...).
  Future<void> persist() async {
    final d = _draft;
    if (d == null) return;
    await _store.save(d);
    notifyListeners();
  }

  /// Descarta o treino: some do aparelho sem nunca ter existido na API.
  Future<void> discard() async {
    _loaded = true;
    _draft = null;
    await _store.clear();
    notifyListeners();
  }

  Duration get elapsed {
    final d = _draft;
    if (d == null) return Duration.zero;
    final span = DateTime.now().toUtc().difference(d.startedAt.toUtc());
    return span.isNegative ? Duration.zero : span;
  }

  /// Monta o payload que a API espera, descartando as séries não registradas.
  CreateCompletedSessionRequest? toRequest(bool promoteAddedToRoutine, {int? perceivedEffort, String? observation}) {
    final d = _draft;
    if (d == null) return null;

    List<CompletedStageInput>? stages(DraftSet set) {
      final done = set.stages
          .where((st) => st.weight != null || (st.reps ?? 0) > 0)
          .map((st) => CompletedStageInput(st.label, st.weight, (st.reps ?? 0) > 0 ? st.reps : null))
          .toList();
      return done.isEmpty ? null : done;
    }

    final exercises = d.exercises
        .map((e) {
          final recorded = e.skipped ? <DraftSet>[] : e.sets.where((s) => s.recorded).toList();
          return CompletedSessionExerciseInput(
            routineExerciseId: e.routineExerciseId,
            exerciseId: e.exerciseId,
            sets: [
              for (var i = 0; i < recorded.length; i++)
                CompletedSetInput(
                  setNumber: i + 1,
                  usedWeight: recorded[i].weight,
                  performedReps: recorded[i].reps,
                  setType: recorded[i].setType,
                  wentToFailure: recorded[i].wentToFailure,
                  // 0 s = não medido: a API só aceita de 1 s a 24 h e recusaria o treino todo.
                  executionTimeSeconds: (recorded[i].durationSeconds ?? 0) > 0 ? recorded[i].durationSeconds : null,
                  speed: recorded[i].speed,
                  stages: stages(recorded[i]),
                  band: recorded[i].band,
                  distanceMeters: recorded[i].distanceMeters,
                ),
            ],
            // Só o avulso que veio de uma troca diz quem substituiu.
            replacesRoutineExerciseId: e.routineExerciseId == null ? e.original?.routineExerciseId : null,
            skipped: e.skipped,
            executionOrder: e.executionOrder,
          );
        })
        // Pulado só faz sentido para item do plano; avulso pulado simplesmente some.
        .where((e) => e.sets.isNotEmpty || (e.skipped && e.routineExerciseId != null))
        .toList();

    return CreateCompletedSessionRequest(
      routineId: d.routineId,
      startedAt: d.startedAt,
      endedAt: DateTime.now().toUtc(),
      promoteAddedToRoutine: promoteAddedToRoutine,
      exercises: exercises,
      perceivedEffort: perceivedEffort,
      observation: observation,
    );
  }
}

/// `IRestNotifier`: avisa o fim do descanso com o app em segundo plano ou a tela
/// bloqueada. A página só informa o fim do descanso em curso (`null` = nenhum); agendar e
/// cancelar é decisão da implementação nativa (frente do Treinar).
abstract interface class RestNotifier {
  void setRestEnd(DateTime? endAt, String exerciseName);
}

class NoRestNotifier implements RestNotifier {
  const NoRestNotifier();
  @override
  void setRestEnd(DateTime? endAt, String exerciseName) {}
}

/// `IHapticAlert`: retorno tátil curto de alerta (fim do descanso).
abstract interface class HapticAlert {
  Future<void> vibrate();
}
