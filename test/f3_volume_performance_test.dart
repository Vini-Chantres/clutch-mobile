// Portados de TrainingVolumeTests.cs e TrainingPerformanceTests.cs do APP.
import 'package:clutch/training/training_models.dart';
import 'package:clutch/training/training_performance.dart';
import 'package:clutch/training/training_volume.dart';
import 'package:flutter_test/flutter_test.dart';

// Aceitação com o plano real "Vinicius — 5x semana" (5 rotinas, 101 séries).
const _catalog = [
  ('Step-Up Na Caixa (Peso Corporal)', 'Quadríceps', ['Glúteo máximo']),
  ('Agachamento no Smith', 'Quadríceps', ['Glúteo máximo', 'Adutores']),
  ('Cadeira Extensora Unilateral', 'Quadríceps', <String>[]),
  ('Afundo (peso corporal)', 'Quadríceps', ['Glúteo máximo']),
  ('Mesa Flexora', 'Posteriores de coxa', ['Panturrilha (gastrocnêmio)']),
  ('Panturrilha Sentado na Máquina', 'Panturrilha (sóleo)', ['Panturrilha (gastrocnêmio)']),
  ('Rollout Ajoelhado Com Roda', 'Reto abdominal', ['Latíssimo do dorso', 'Core']),
  ('Flexão De Braço', 'Peitoral maior', ['Tríceps braquial', 'Deltoide anterior', 'Core']),
  ('Supino Inclinado na Máquina', 'Peitoral (porção clavicular)', ['Deltoide anterior', 'Tríceps braquial']),
  ('Puxada Alta com Triangulo', 'Latíssimo do dorso', ['Bíceps braquial', 'Braquial / braquiorradial']),
  ('Rosca Martelo Cruzada (cross body)', 'Braquial / braquiorradial', ['Bíceps braquial']),
  ('Tríceps Francês com Halter (bilateral)', 'Tríceps braquial', <String>[]),
  ('Crossover Polia Média', 'Peitoral maior', ['Deltoide anterior']),
  ('Prancha Frontal', 'Core', ['Reto abdominal']),
  ('Hiperextensão Lombar no Banco Romano', 'Eretores da espinha', ['Glúteo máximo', 'Posteriores de coxa']),
  ('Crucifixo Inverso no Voador', 'Deltoide posterior', ['Trapézio médio', 'Romboides']),
  ('Remada Unilateral com Halter (serrote)', 'Latíssimo do dorso', ['Romboides', 'Deltoide posterior', 'Bíceps braquial']),
  ('Puxada Aberta Máquina Articulada', 'Latíssimo do dorso', ['Bíceps braquial', 'Romboides', 'Trapézio médio']),
  ('Remada Máquina pegada neutra', 'Latíssimo do dorso', ['Romboides', 'Bíceps braquial', 'Braquial / braquiorradial']),
  ('Rosca Scott na Máquina', 'Bíceps braquial', ['Braquial / braquiorradial']),
  ('Prancha Lateral', 'Oblíquos', ['Glúteo médio', 'Core']),
  ('Stiff Unilateral com Halter (RDL unilateral)', 'Posteriores de coxa', ['Glúteo máximo', 'Glúteo médio', 'Core']),
  ('Elevação Pélvica na Máquina', 'Glúteo máximo', ['Posteriores de coxa', 'Quadríceps']),
  ('Leg Press Horizontal', 'Quadríceps', ['Glúteo máximo', 'Adutores']),
  ('Panturrilha no Leg Press Horizontal', 'Panturrilha (gastrocnêmio)', ['Panturrilha (sóleo)']),
  ('Cadeira Adutora', 'Adutores', <String>[]),
  ('Desenvolvimento Máquina Articulada', 'Deltoide anterior', ['Deltoide lateral', 'Tríceps braquial']),
  ('Rosca Direta Com Barra W', 'Bíceps braquial', ['Braquial / braquiorradial']),
  ('Tríceps Testa com Barra W', 'Tríceps braquial', <String>[]),
  ('Remada Baixa com Triângulo', 'Latíssimo do dorso', ['Romboides', 'Trapézio médio', 'Bíceps braquial']),
  ('Abdominal na Máquina (crunch)', 'Reto abdominal', ['Oblíquos']),
];

const _plan = [
  ('Pernas 1', [('Step-Up Na Caixa (Peso Corporal)', 2), ('Agachamento no Smith', 3), ('Cadeira Extensora Unilateral', 3), ('Afundo (peso corporal)', 3), ('Mesa Flexora', 2), ('Panturrilha Sentado na Máquina', 2)]),
  ('superior 1', [('Rollout Ajoelhado Com Roda', 2), ('Flexão De Braço', 2), ('Supino Inclinado na Máquina', 3), ('Puxada Alta com Triangulo', 3), ('Rosca Martelo Cruzada (cross body)', 2), ('Tríceps Francês com Halter (bilateral)', 2), ('Crossover Polia Média', 3)]),
  ('Costas', [('Prancha Frontal', 3), ('Hiperextensão Lombar no Banco Romano', 3), ('Crucifixo Inverso no Voador', 3), ('Remada Unilateral com Halter (serrote)', 4), ('Puxada Aberta Máquina Articulada', 4), ('Remada Máquina pegada neutra', 3), ('Rosca Scott na Máquina', 2), ('Rosca Martelo Cruzada (cross body)', 2)]),
  ('Pernas 2', [('Prancha Lateral', 4), ('Stiff Unilateral com Halter (RDL unilateral)', 2), ('Elevação Pélvica na Máquina', 4), ('Leg Press Horizontal', 3), ('Panturrilha no Leg Press Horizontal', 3), ('Mesa Flexora', 2), ('Cadeira Adutora', 3)]),
  ('Superiores', [('Desenvolvimento Máquina Articulada', 4), ('Rosca Direta Com Barra W', 4), ('Tríceps Testa com Barra W', 4), ('Remada Baixa com Triângulo', 4), ('Crossover Polia Média', 4), ('Abdominal na Máquina (crunch)', 4)]),
];

final _exercises = [
  for (final (name, primary, secondary) in _catalog) Exercise(id: name, name: name, muscleGroup: primary, secondaryMuscles: secondary),
];

WorkoutPlan _buildPlan({int perWeek = 5, List<(String, List<(String, int)>)> plan = _plan, String setType = 'normal'}) =>
    WorkoutPlan(
      id: 'p',
      name: 'Vinicius — 5x semana',
      ownerId: 'o',
      ownerName: 'Vinicius',
      createdById: 'c',
      startDate: DateTime.now(),
      active: true,
      workoutsPerWeek: perWeek,
      routines: [
        for (var i = 0; i < plan.length; i++)
          RoutineView(id: 'r$i', name: plan[i].$1, sortOrder: i, exercises: [
            for (var j = 0; j < plan[i].$2.length; j++)
              RoutineExerciseView(
                id: 'e$i$j',
                exerciseId: plan[i].$2[j].$1,
                exerciseName: plan[i].$2[j].$1,
                sortOrder: j,
                sets: [
                  for (var n = 1; n <= plan[i].$2[j].$2; n++)
                    PlannedSet(id: 's$n', setNumber: n, targetReps: 10, targetLoad: 20, setType: setType, restSeconds: 60),
                ],
              ),
          ]),
      ],
    );

void _expectMap(Map<String, double> actual, Map<String, double> expected) {
  expect(actual.length, expected.length, reason: '$actual');
  for (final e in expected.entries) {
    expect(actual[e.key], closeTo(e.value, 1e-9), reason: e.key);
  }
}

void main() {
  group('TrainingVolume', () {
    test('programado por grupo bate com os números de aceitação', () {
      final result = TrainingVolume.programmed(_buildPlan(), _exercises);
      expect(result.totalSets, 101);
      _expectMap(result.byGroup, {
        'Costas': 23.5, 'Bíceps': 19, 'Quadríceps': 16, 'Ombros': 15, 'Abdômen / Core': 15,
        'Glúteos': 14, 'Peito': 12, 'Tríceps': 10.5, 'Posterior de coxa': 9.5, 'Panturrilha': 7, 'Adutores': 6,
      });
    });

    test('programado por parte bate com os números de aceitação', () {
      _expectMap(TrainingVolume.programmed(_buildPlan(), _exercises).byPart, {
        'Latíssimo do dorso': 19, 'Bíceps braquial': 17, 'Quadríceps': 16, 'Glúteo máximo': 12,
        'Tríceps braquial': 10.5, 'Deltoide anterior': 10, 'Braquial / braquiorradial': 10,
        'Posteriores de coxa': 9.5, 'Peitoral maior': 9, 'Romboides': 9, 'Core': 8, 'Reto abdominal': 7.5,
        'Adutores': 6, 'Oblíquos': 6, 'Panturrilha (gastrocnêmio)': 6, 'Trapézio médio': 5.5,
        'Deltoide posterior': 5, 'Panturrilha (sóleo)': 3.5, 'Peitoral (porção clavicular)': 3,
        'Eretores da espinha': 3, 'Glúteo médio': 3, 'Deltoide lateral': 2,
      });
    });

    test('com peso secundário cheio voltam os números antigos', () {
      final items = _buildPlan()
          .routines
          .expand((r) => r.exercises)
          .map((e) => VolumeItem(e.exerciseId, e.exerciseName, null, e.sets.length.toDouble()));
      _expectMap(TrainingVolume.compute(items, _exercises, 1, 1).byPart, {
        'Bíceps braquial': 28, 'Glúteo máximo': 20, 'Latíssimo do dorso': 20, 'Quadríceps': 18, 'Romboides': 18,
        'Braquial / braquiorradial': 16, 'Deltoide anterior': 16, 'Tríceps braquial': 15, 'Core': 13,
        'Posteriores de coxa': 13, 'Trapézio médio': 11, 'Adutores': 9, 'Panturrilha (gastrocnêmio)': 9,
        'Peitoral maior': 9, 'Reto abdominal': 9, 'Oblíquos': 8, 'Deltoide posterior': 7, 'Glúteo médio': 6,
        'Panturrilha (sóleo)': 5, 'Deltoide lateral': 4, 'Eretores da espinha': 3, 'Peitoral (porção clavicular)': 3,
      });
    });

    test('rosca conta uma vez no grupo Bíceps', () {
      final r = TrainingVolume.programmed(_buildPlan(perWeek: 1, plan: [('A', [('Rosca Direta Com Barra W', 3)])]), _exercises);
      expect(r.byPart['Bíceps braquial'], 3);
      expect(r.byPart['Braquial / braquiorradial'], 1.5);
      expect(r.byGroup['Bíceps'], 3);
    });

    test('aquecimento não conta', () {
      final r = TrainingVolume.programmed(_buildPlan(setType: 'warmup'), _exercises);
      expect(r.totalSets, 0);
      expect(r.byGroup, isEmpty);
    });

    test('três rotinas 5x por semana usam o fator 5/3', () {
      final plan = _buildPlan(plan: [('A', [('Cadeira Adutora', 3)]), ('B', [('Cadeira Adutora', 3)]), ('C', [('Cadeira Adutora', 3)])]);
      expect(TrainingVolume.weeklyFactor(plan), closeTo(5 / 3, 1e-12));
      expect(TrainingVolume.programmed(plan, _exercises).byGroup['Adutores'], closeTo(15, 0.0001));
    });

    test('alongamento fica fora do volume', () {
      const stretch = Exercise(
          id: 'x', name: 'Alongamento de posterior', muscleGroup: 'Posteriores de coxa', trackingType: 'duration', bodyPart: 'Alongamento');
      expect(TrainingVolume.compute([VolumeItem(stretch.id, stretch.name, null, 3)], [stretch], 1).totalSets, 0);
    });

    test('músculo fora do mapa vai para Outros; caixa e acento não importam', () {
      expect(TrainingVolume.groupOf('Serrátil anterior'), TrainingVolume.otherGroup);
      expect(TrainingVolume.groupOf('deltoide ANTERIOR'), 'Ombros');
    });

    test('realizado tira a média por semana e pula o aquecimento', () {
      final session = PerformanceSession('s', 'r', 'A', 'p', 'P', DateTime.now(), [
        const PerformanceExercise('Cadeira Adutora', 'Cadeira Adutora', 'weightreps', false, [
          PerformanceSet(1, 'warmup', 20, 15, null),
          PerformanceSet(2, 'normal', 40, 12, null),
          PerformanceSet(3, 'normal', 40, 12, null),
          PerformanceSet(4, 'failure', 40, 10, null),
          PerformanceSet(5, 'dropset', 30, 10, null),
        ]),
      ]);
      expect(TrainingVolume.performed([session, session], _exercises, 4).byGroup['Adutores'], 2);
    });
  });

  group('TrainingPerformance', () {
    var n = 0;
    PerformanceSession session(DateTime date, List<PerformanceExercise> exercises) =>
        PerformanceSession('s${n++}', 'r', 'Pernas', 'p', 'Plano', date, exercises);
    PerformanceExercise weighted(List<(double, int, String)> sets) => PerformanceExercise('squat', 'Agachamento', 'weightreps', false,
        [for (var i = 0; i < sets.length; i++) PerformanceSet(i + 1, sets[i].$3, sets[i].$1, sets[i].$2, null)]);
    final now = DateTime.now();

    test('Epley usa a melhor série e ignora o aquecimento', () {
      final entry = TrainingPerformance.analyze([
        session(now, [weighted([(100, 10, 'warmup'), (60, 10, 'normal'), (62.5, 8, 'normal')])]),
      ]).single;
      expect(entry.score, closeTo(80, 1e-9));
      expect(entry.tonnage, 60 * 10 + 62.5 * 8);
      expect(entry.sets, hasLength(2));
    });

    test('a primeira sessão é a base e uma segunda maior é PR', () {
      final entries = TrainingPerformance.analyze([
        session(now.subtract(const Duration(days: 7)), [weighted([(60, 10, 'normal')])]),
        session(now.subtract(const Duration(days: 3)), [weighted([(60, 8, 'normal')])]),
        session(now, [weighted([(65, 10, 'normal')])]),
      ]);
      expect(entries.map((e) => e.isPr), [false, false, true]);
      expect(entries[2].previousBest, closeTo(80, 1e-9));
    });

    test('com linha de base, PR e ranking olham o histórico inteiro', () {
      final baseline = PerformanceBaseline(
          planId: 'p', exerciseId: 'squat', firstDate: now.subtract(const Duration(days: 200)),
          firstWeightScore: 60, firstReps: 10, bestWeightScore: 100, bestReps: 12);
      final entries = TrainingPerformance.analyze([
        // 75 × (1 + 10/30) = 100: igual à melhor marca antiga não é PR.
        session(now.subtract(const Duration(days: 10)), [weighted([(75, 10, 'normal')])]),
        session(now.subtract(const Duration(days: 3)), [weighted([(80, 10, 'normal')])]),
      ], [baseline]);
      expect(entries.map((e) => e.isPr), [false, true]);
      expect(entries[0].previousBest, 100);

      final month = TrainingPerformance.rangeOf(PerformancePeriod.month, now, null);
      final row = TrainingPerformance.ranking(entries, month, [baseline]).single;
      expect(row.progress, closeTo(80 * (1 + 10 / 30) / 60 - 1, 0.0001));
    });

    test('isometria é medida em segundos', () {
      final entry = TrainingPerformance.analyze([
        session(now, [
          const PerformanceExercise('plank', 'Prancha', 'duration', false,
              [PerformanceSet(1, 'normal', null, null, 45), PerformanceSet(2, 'normal', null, null, 60)]),
        ]),
      ]).single;
      expect(entry.kind, 's');
      expect(entry.score, 60);
      expect(entry.tonnage, 0);
    });

    test('os períodos seguem as regras', () {
      final today = DateTime(2026, 10, 22); // quinta-feira
      final week = TrainingPerformance.rangeOf(PerformancePeriod.week, today, DateTime(2026, 8, 3));
      expect(week.from, DateTime(2026, 10, 19));
      expect(week.weeks, 1);
      expect(TrainingPerformance.plannedWorkouts(week, 5), 3);

      final month = TrainingPerformance.rangeOf(PerformancePeriod.month, today, null);
      expect(month.from, DateTime(2026, 9, 25));
      expect(TrainingPerformance.plannedWorkouts(month, 5), 20);
    });

    test('progresso do ranking = melhor do período ÷ primeira sessão', () {
      final entries = TrainingPerformance.analyze([
        session(now.subtract(const Duration(days: 60)), [weighted([(60, 10, 'normal')])]),
        session(now, [weighted([(72, 10, 'normal')])]),
      ]);
      final month = TrainingPerformance.rangeOf(PerformancePeriod.month, now, null);
      final row = TrainingPerformance.ranking(entries, month).single;
      expect(row.sessions, 1);
      expect(row.progress, closeTo(0.2, 1e-9));
    });

    test('tonelagem em pt-BR', () {
      expect(TrainingPerformance.formatTonnage(850), '850 kg');
      expect(TrainingPerformance.formatTonnage(1250), '1,3 t');
      expect(TrainingPerformance.formatTonnage(2000), '2 t');
    });
  });
}
