// Portados de ActiveWorkoutRequestTests.cs e SessionCircuitsTests.cs do APP, mais o
// rascunho guardado no aparelho.
import 'dart:convert';

import 'package:clutch/training/active_workout_state.dart';
import 'package:clutch/training/session_circuits.dart';
import 'package:clutch/training/training_models.dart';
import 'package:clutch/training/workout_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ActiveWorkoutState> _withDraft(WorkoutDraft draft) async {
  final state = ActiveWorkoutState(MemoryWorkoutDraftStore());
  await state.start(draft);
  return state;
}

DraftExercise _exercise(String name, List<DraftSet> sets) => DraftExercise(routineExerciseId: 're-$name', exerciseName: name, sets: sets);

DraftSet _set(bool recorded, {double? weight = 40, int? reps = 10}) => DraftSet(weight: weight, reps: reps, recorded: recorded);

WorkoutDraft _draft(List<DraftExercise> exercises) => WorkoutDraft(
    routineId: 'r',
    routineName: 'Treino A',
    startedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 40)),
    exercises: exercises);

List<DraftExercise> _named(List<String> names) => [for (final n in names) DraftExercise(exerciseName: n)];
List<String> _names(List<DraftExercise> l) => l.map((e) => e.exerciseName).toList();

void main() {
  group('ActiveWorkoutState.toRequest', () {
    test('duração zero vai como não medida', () async {
      final state = await _withDraft(_draft([
        _exercise('Prancha', [DraftSet(durationSeconds: 0, recorded: true), DraftSet(durationSeconds: 600, recorded: true)]),
      ]));
      expect(state.toRequest(false)!.exercises.single.sets.map((s) => s.executionTimeSeconds), [null, 600]);
    });

    test('só as séries registradas sobem', () async {
      final state = await _withDraft(_draft([_exercise('Supino', [_set(true), _set(false), _set(true)])]));
      expect(state.toRequest(false)!.exercises.single.sets, hasLength(2));
    });

    test('exercício sem série registrada fica de fora', () async {
      final state = await _withDraft(_draft([_exercise('Supino', [_set(true)]), _exercise('Rosca', [_set(false)])]));
      expect(state.toRequest(false)!.exercises.single.sets, hasLength(1));
    });

    test('número da série é recontado, não herdado', () async {
      final state = await _withDraft(_draft([_exercise('Supino', [_set(false), _set(true), _set(false), _set(true)])]));
      expect(state.toRequest(false)!.exercises[0].sets.map((s) => s.setNumber), [1, 2]);
    });

    test('duração e velocidade vão junto', () async {
      final state =
          await _withDraft(_draft([_exercise('Esteira', [DraftSet(recorded: true, durationSeconds: 1110, speed: 12.5)])]));
      final set = state.toRequest(false)!.exercises[0].sets[0];
      expect(set.executionTimeSeconds, 1110);
      expect(set.speed, 12.5);
    });

    test('PSE e observação vão junto', () async {
      final state = await _withDraft(_draft([_exercise('Supino', [_set(true)])]));
      final request = state.toRequest(false, perceivedEffort: 8, observation: 'Treino forte, sem dor.')!;
      expect(request.perceivedEffort, 8);
      expect(request.observation, 'Treino forte, sem dor.');
    });

    test('nada registrado = nenhum exercício', () async {
      final state = await _withDraft(_draft([_exercise('Supino', [_set(false)])]));
      expect(state.toRequest(false)!.exercises, isEmpty);
    });

    test('sem rascunho não há o que enviar', () {
      expect(ActiveWorkoutState(MemoryWorkoutDraftStore()).toRequest(false), isNull);
    });

    test('item do plano pulado vai sem séries; avulso pulado some', () async {
      final skipped = _exercise('Supino', [_set(true)])..skipped = true;
      final adHoc = DraftExercise(exerciseId: 'x', exerciseName: 'Avulso', sets: [_set(true)], skipped: true);
      final state = await _withDraft(_draft([skipped, adHoc]));
      final e = state.toRequest(false)!.exercises.single;
      expect(e.skipped, isTrue);
      expect(e.sets, isEmpty);
    });
  });

  group('SessionCircuits', () {
    test('juntar cria o circuito e traz o escolhido logo depois', () {
      final list = _named(['A', 'B', 'C', 'D']);
      final id = SessionCircuits.join(list, list[0], list[3]);
      expect(_names(list), ['A', 'D', 'B', 'C']);
      expect(list.where((e) => e.circuitId == id).map((e) => e.exerciseName), ['A', 'D']);
    });

    test('juntar a um circuito existente vai para o fim e zera a combinação', () {
      final list = _named(['A', 'B', 'C', 'D']);
      final id = SessionCircuits.join(list, list[1], list[2]);
      for (final e in list) {
        e.combinationType = e.circuitId == null ? null : 'pre';
      }
      expect(SessionCircuits.join(list, list[2], list[0]), id);
      expect(_names(list), ['B', 'C', 'A', 'D']);
      expect(list.take(3).every((e) => e.circuitId == id && e.combinationType == null), isTrue);
      expect(list[3].circuitId, isNull);
    });

    test('candidatos são só os soltos', () {
      final list = _named(['A', 'B', 'C', 'D']);
      SessionCircuits.join(list, list[0], list[1]);
      expect(SessionCircuits.candidates(list, list[0]).map((e) => e.exerciseName), ['C', 'D']);
    });

    test('desfazer solta todos e mantém a ordem', () {
      final list = _named(['A', 'B', 'C']);
      final other = SessionCircuits.join(list, list[0], list[1]);
      list[2].circuitId = 'outro';
      SessionCircuits.split(list, list[1]);
      expect(_names(list), ['A', 'B', 'C']);
      expect(list.any((e) => e.circuitId == other), isFalse);
      expect(list[2].circuitId, 'outro');
    });
  });

  group('rascunho no aparelho', () {
    test('vai e volta das preferências com tudo', () async {
      SharedPreferences.setMockInitialValues({});
      final store = PreferencesWorkoutDraftStore(await SharedPreferences.getInstance());
      final draft = _draft([
        DraftExercise(
          routineExerciseId: 're',
          exerciseName: 'Supino',
          plannedSets: [const PlannedSet(id: 'p1', setNumber: 1, targetReps: 10, targetLoad: 40, restSeconds: 90)],
          sets: [DraftSet(weight: 42.5, reps: 8, recorded: true, stages: [DraftStage(label: 'Redução 1', weight: 30, reps: 6)])],
          original: DraftOriginal(routineExerciseId: 'orig', exerciseName: 'Crucifixo'),
        ),
      ]);
      await store.save(draft);
      final loaded = (await store.load())!;
      expect(jsonEncode(loaded.toJson()), jsonEncode(draft.toJson()));
      expect(loaded.exercises.single.sets.single.stages.single.weight, 30);
      expect(loaded.totalVolume, 42.5 * 8);
    });

    test('rascunho corrompido é descartado', () async {
      SharedPreferences.setMockInitialValues({PreferencesWorkoutDraftStore.key: '{quebrado'});
      final prefs = await SharedPreferences.getInstance();
      expect(await PreferencesWorkoutDraftStore(prefs).load(), isNull);
      expect(prefs.getString(PreferencesWorkoutDraftStore.key), isNull);
    });

    test('minutos e segundos projetam a duração', () {
      final set = DraftSet(durationSeconds: 125);
      expect((set.durationMinutes, set.durationRemainderSeconds), (2, 5));
      set.durationMinutes = 10;
      expect(set.durationSeconds, 605);
      set.durationRemainderSeconds = 0;
      expect(set.durationSeconds, 600);
    });
  });
}
