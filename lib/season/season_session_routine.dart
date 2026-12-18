import '../training/training_models.dart';
import 'season_training_models.dart';

/// `SeasonSessionRoutine.cs`: ponte entre a sessão da temporada e o montador da Biblioteca
/// (`PlanBuilder`). Abre a sessão como um plano de uma rotina e resume o treino montado para a
/// lista da gaveta.
abstract final class SeasonSessionRoutine {
  /// Plano de uma rotina para o montador: o treino já montado ou, sem ele, os exercícios gerados.
  static WorkoutPlan toPlan(String title, RoutineInput? routine, List<SeasonTrainingExercise> generated, List<Exercise> catalog) {
    final byId = {for (final x in catalog.reversed) x.id: x};
    RoutineExerciseView view(int order, String exerciseId, String? notes, List<PlannedSet> sets, [RoutineExerciseInput? source]) {
      final ex = byId[exerciseId];
      return RoutineExerciseView(
        id: 'ssn-e$order',
        exerciseId: exerciseId,
        exerciseName: ex?.name ?? '',
        muscleGroup: ex?.muscleGroup,
        notes: notes,
        sortOrder: order,
        trackingType: ex?.trackingType ?? ExerciseTracking.weightReps,
        sets: sets,
        circuitId: source?.circuitId,
        combinationType: source?.combinationType,
        exerciseMethod: source?.exerciseMethod,
        methodParams: source?.methodParams,
      );
    }

    final exercises = routine != null
        ? [
            for (final (i, e) in routine.exercises.indexed)
              view(i, e.exerciseId, e.notes, [
                for (final s in e.sets)
                  PlannedSet(
                    id: 'ssn-s$i-${s.setNumber}',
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
                    stages: s.stages,
                  ),
              ], e),
          ]
        // Gerado: só os que têm exercício do catálogo; a carga do % do 1RM vira carga fixa.
        : [
            for (final (i, e) in generated.where((e) => e.exerciseId != null).indexed)
              view(i, e.exerciseId!, null, [
                for (var n = 1; n <= e.sets; n++)
                  PlannedSet(
                    id: 'ssn-s$i-$n',
                    setNumber: n,
                    targetReps: reps(e.reps).$1,
                    targetLoad: e.targetKg,
                    targetRepsMax: reps(e.reps).$2,
                    rir: '${e.rir}',
                  ),
              ]),
          ];

    return WorkoutPlan(
      id: 'season-session',
      name: title,
      ownerId: '',
      ownerName: '',
      createdById: '',
      startDate: DateTime.now(),
      active: true,
      routines: [
        RoutineView(
          id: 'season-session-routine',
          name: title,
          sortOrder: 0,
          exercises: exercises,
          notes: routine?.notes,
          studentTitle: routine?.studentTitle,
          coverExerciseId: routine?.coverExerciseId,
        ),
      ],
    );
  }

  /// Resumo para a lista da gaveta: séries, reps e RIR da 1ª série, como a API resume.
  static List<SeasonTrainingExercise> summary(RoutineInput routine, List<Exercise> catalog) => [
    for (final e in routine.exercises)
      () {
        // Aquecimento não conta: o resumo mostra as séries de trabalho (sem elas, todas).
        var work = e.sets.where((s) => (s.setType ?? '').toLowerCase() != 'warmup').toList();
        if (work.isEmpty) work = [...e.sets];
        work.sort((a, b) => a.setNumber.compareTo(b.setNumber));
        final first = work.firstOrNull;
        final min = first?.targetReps, max = first?.targetRepsMax;
        final digit = RegExp(r'\d').firstMatch(first?.rir ?? '')?.group(0);
        return SeasonTrainingExercise(
          exerciseId: e.exerciseId,
          name: catalog.where((x) => x.id == e.exerciseId).firstOrNull?.name ?? '',
          pattern: '',
          patternName: '',
          sets: work.length,
          reps: min == null ? '' : max != null && max != min ? '$min–$max' : '$min',
          rir: digit == null ? 0 : int.parse(digit),
        );
      }(),
  ];

  /// "8–12" → (8, 12); "6" → (6, null); texto sem número → (null, null).
  static (int?, int?) reps(String reps) {
    final m = RegExp(r'(\d+)(?:\s*[–-]\s*(\d+))?').firstMatch(reps);
    if (m == null) return (null, null);
    final min = int.parse(m.group(1)!);
    final max = m.group(2) == null ? null : int.parse(m.group(2)!);
    return (min, max != null && max > min ? max : null);
  }
}
