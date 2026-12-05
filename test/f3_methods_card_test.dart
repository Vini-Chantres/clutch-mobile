// Portados de TrainingMethodsTests.cs, StudentRoutineCardTests.cs, CircuitLayoutTests.cs e
// SetTypesTests.cs do APP.
import 'package:clutch/training/circuit_layout.dart';
import 'package:clutch/training/plan_editing.dart';
import 'package:clutch/training/set_types.dart';
import 'package:clutch/training/student_routine_card.dart';
import 'package:clutch/training/text_key.dart';
import 'package:clutch/training/training_methods.dart';
import 'package:clutch/training/training_models.dart';
import 'package:flutter_test/flutter_test.dart';

PlanSetDraft _set(int n, double? load, {int reps = 10, int rest = 90}) =>
    PlanSetDraft(setNumber: n, targetLoad: load, targetReps: reps, targetRepsMax: reps + 2, restSeconds: rest, setType: 'normal');

PlanExerciseDraft _exercise(List<PlanSetDraft> sets) => PlanExerciseDraft(sets: sets);

var _id = 0;
Exercise _ex(String name, String group, {String? pattern, String? equipment, String? image = 'img.webp', List<String>? secondary}) =>
    Exercise(id: 'x${_id++}', name: name, muscleGroup: group, equipment: equipment, imageUrl: image, movementPattern: pattern,
        secondaryMuscles: secondary);

RoutineExerciseView _item(Exercise e, int order,
        {int sets = 3, int reps = 10, int? rest = 60, String? rir, String? circuit, String setType = 'normal'}) =>
    RoutineExerciseView(
      id: 'i${_id++}',
      exerciseId: e.id,
      exerciseName: e.name,
      muscleGroup: e.muscleGroup,
      sortOrder: order,
      circuitId: circuit,
      sets: [
        for (var n = 1; n <= sets; n++)
          PlannedSet(id: 's$n', setNumber: n, targetReps: reps, setType: setType, restSeconds: rest, rir: rir),
      ],
    );

RoutineView _routine(List<RoutineExerciseView> items, {String? studentTitle, String? cover}) => RoutineView(
    id: 'r', name: 'Treino D - Full Body', sortOrder: 0, exercises: items, studentTitle: studentTitle, coverExerciseId: cover);

void main() {
  group('TrainingMethods', () {
    test('drop set em 40 dá 28 e 20 e acompanha a matriz até 50', () {
      final set = _set(1, 40);
      final exercise = _exercise([set]);
      TrainingMethods.applySetMethod(exercise, set, 'dropset', TrainingMethods.defaults(TrainingMethods.setMethod('dropset')!), null);
      expect(set.stages.map((s) => s.load), [28, 20]);
      expect(set.stages.first.label, 'Redução 1 · −30%');

      TrainingMethods.onLoadChanged(exercise, set, 50, null);
      expect(set.stages.map((s) => s.load), [35, 25]);
    });

    for (final (load, equipment, expected) in [
      (41.0, 'Barra', 42.0),
      (41.0, 'Polia', 40.0),
      (43.0, 'Máquina', 45.0),
      (1.0, 'Máquina', 5.0),
      (19.6, null, 20.0),
    ]) {
      test('carga $load em $equipment arredonda para $expected', () {
        expect(TrainingMethods.round(load, equipment), expected);
      });
    }

    test('peso corporal não tem carga', () => expect(TrainingMethods.round(30, 'Peso corporal'), isNull));

    test('passos do personal sobrepõem o padrão e JSON inválido mantém o padrão', () {
      expect(TrainingMethods.increments('{"Máquina":2.5}')['Máquina'], 2.5);
      expect(TrainingMethods.increments('não é json')['Máquina'], 5);
      expect(TrainingMethods.increments(null)['máquina'], 5, reason: 'sem diferença de maiúscula');
    });

    test('pirâmide acompanha a matriz até a edição à mão e volta a acompanhar', () {
      final exercise = _exercise([_set(1, 50), _set(2, 50), _set(3, 50)]);
      TrainingMethods.applyExerciseMethod(exercise, 'pir_cresc', TrainingMethods.defaults(TrainingMethods.exerciseMethod('pir_cresc')!), null);
      expect(exercise.sets.map((s) => s.targetLoad), [50, 55, 60]);
      expect(exercise.sets.map((s) => s.targetReps), [10, 8, 6]);
      expect(exercise.methodParams, '{"passo":10}');

      TrainingMethods.onLoadChanged(exercise, exercise.sets[0], 60, null);
      expect(exercise.sets.map((s) => s.targetLoad), [60, 66, 72]);

      TrainingMethods.onLoadChanged(exercise, exercise.sets[2], 70, null);
      expect(exercise.sets[2].lockedManual, isTrue);
      TrainingMethods.onLoadChanged(exercise, exercise.sets[0], 50, null);
      expect(exercise.sets.map((s) => s.targetLoad), [50, 55, 70]);

      TrainingMethods.relink(exercise, exercise.sets[2], null);
      expect(exercise.sets[2].lockedManual, isFalse);
      expect(exercise.sets[2].targetLoad, 60);
    });

    test('descanso da matriz vai para as retas com o mesmo valor', () {
      final warmup = PlanSetDraft(setNumber: 1, targetLoad: 20, restSeconds: 90, setType: 'warmup');
      final exercise = _exercise([_set(2, 40), _set(3, 40), _set(4, 40, rest: 120)]);
      exercise.sets.insert(0, warmup);
      TrainingMethods.onRestChanged(exercise, exercise.sets[1], 60);
      expect(exercise.sets.map((s) => s.restSeconds), [90, 60, 60, 120]);
    });

    for (final key in ['dropset', 'restpause', 'myoreps', 'cluster', 'warmup']) {
      test('método de série $key não mexe no descanso', () {
        final set = _set(1, 40, rest: 75);
        final exercise = _exercise([set, _set(2, 40, rest: 75)]);
        TrainingMethods.applySetMethod(exercise, set, key, TrainingMethods.defaults(TrainingMethods.setMethod(key)!), 'Barra');
        expect(exercise.sets.every((s) => s.restSeconds == 75), isTrue);
      });
    }

    for (final key in ['pir_cresc', 'pir_decr', 'topset', 'm21']) {
      test('método de exercício $key não mexe no descanso', () {
        final exercise = _exercise([_set(1, 40, rest: 75), _set(2, 40, rest: 80)]);
        TrainingMethods.applyExerciseMethod(exercise, key, TrainingMethods.defaults(TrainingMethods.exerciseMethod(key)!), 'Barra');
        expect(exercise.sets.map((s) => s.restSeconds), [75, 80]);
      });
    }

    test('combinar 3 e 2 séries dá 3 voltas sem descanso no primeiro', () {
      final first = _exercise([_set(1, 40), _set(2, 40), _set(3, 40)]);
      final second = _exercise([_set(1, 20), _set(2, 20)]);
      TrainingMethods.combine([first, second]);
      expect(first.sets.length, 3);
      expect(first.sets.every((s) => s.restSeconds == 0), isTrue);
      expect(second.sets.length, 3);
      expect(second.sets.every((s) => s.restSeconds == 90), isTrue);
    });

    test('copiar séries mantém a carga de cada destino e zera o descanso no combinado', () {
      final source = _exercise([_set(1, 50, reps: 8), _set(2, 40, reps: 10), _set(3, 30, reps: 12)]);
      source.sets[0].rir = '1';
      final target = _exercise([_set(1, 20)]);
      TrainingMethods.copySets(source, [CopyTarget(target, null, true)]);
      expect(target.sets.map((s) => s.targetReps), [8, 10, 12]);
      expect(target.sets.map((s) => s.targetLoad), [20, 16, 12]);
      expect(target.sets[0].rir, '1');
      expect(target.sets.every((s) => s.restSeconds == 0), isTrue);
    });

    test('Meu padrão monta séries sem carga', () {
      final sets = TrainingMethods.defaultSets(const MyDefault(4, 8, 12, 60, '2'));
      expect(sets.length, 4);
      expect(
          sets.every((s) => s.targetReps == 8 && s.targetRepsMax == 12 && s.restSeconds == 60 && s.rir == '2' && s.targetLoad == null),
          isTrue);
    });

    test('regra do personal vai e volta em JSON', () {
      final rule = CustomRule.parse('{"stages":[{"label":"A","pct":80,"reps":"6","pause":10}],"sets":[{"pct":90,"deltaReps":2}]}');
      expect(rule.stages.single.pct, 80);
      expect(CustomRule.parse(rule.toJson()).sets.single.deltaReps, 2);
      expect(CustomRule.parse('lixo').stages, isEmpty);
    });

    test('texto de carga', () {
      expect(TrainingMethods.loadText(22.5), '22,5 kg');
      expect(TrainingMethods.loadText(null), 'peso corporal');
    });

    for (final (text, query) in [('Glúteo', 'gluteo'), ('Elevação pélvica', 'ELEVACAO')]) {
      test('busca da biblioteca ignora acento e caixa: $query', () => expect(TextKey.contains(text, query), isTrue));
    }

    test('TextKey.match acha a posição no texto original', () {
      expect(TextKey.match('Elevação pélvica', 'pelvica'), (9, 7));
    });
  });

  group('StudentRoutineCard', () {
    test('pernas e glúteo, com a capa do multiarticular', () {
      final curl = _ex('Cadeira extensora', 'Quadríceps');
      final squat = _ex('Agachamento', 'Quadríceps', pattern: 'agachamento');
      final bridge = _ex('Ponte de glúteo', 'Glúteo máximo', pattern: 'extensao_quadril');
      final card = StudentRoutineCard.build(
          _routine([_item(curl, 0), _item(squat, 1), _item(bridge, 2)]), [curl, squat, bridge], 'Academia');
      expect(card.title, 'Pernas e glúteo');
      expect(card.autoTitle, isTrue);
      expect(card.cover, same(squat));
      expect(card.place, 'na academia');
    });

    test('quatro regiões viram Corpo todo e o circuito no fim é dito', () {
      final chest = _ex('Flexão', 'Peitoral maior');
      final back = _ex('Remada com elástico', 'Latíssimo do dorso', equipment: 'Elástico');
      final legs = _ex('Agachamento', 'Quadríceps');
      final core = _ex('Prancha', 'Core', equipment: 'Peso corporal');
      final card = StudentRoutineCard.build(
          _routine([_item(chest, 0), _item(back, 1), _item(legs, 2, circuit: 'c'), _item(core, 3, circuit: 'c')]),
          [chest, back, legs, core],
          'Domiciliar - Fortalecimento');
      expect(card.title, 'Corpo todo, com circuito no fim');
      expect(card.place, 'em casa');
      expect(card.needs, ['elástico']);
    });

    test('secundários não transformam dois exercícios em Corpo todo', () {
      final plank = _ex('Prancha', 'Core');
      final bridge = _ex('Elevação pélvica', 'Glúteo máximo',
          secondary: ['Posteriores de coxa', 'Quadríceps', 'Core', 'Eretores da espinha']);
      expect(StudentRoutineCard.build(_routine([_item(plank, 0), _item(bridge, 1)]), [plank, bridge], null).title, 'Abdômen e glúteo');
    });

    test('título e capa do personal vencem os automáticos', () {
      final a = _ex('Agachamento', 'Quadríceps', pattern: 'agachamento');
      final b = _ex('Stiff', 'Posteriores de coxa', pattern: 'dobradica');
      final card = StudentRoutineCard.build(_routine([_item(a, 0), _item(b, 1)], studentTitle: 'Dia da perna', cover: b.id), [a, b], null);
      expect(card.title, 'Dia da perna');
      expect(card.autoTitle, isFalse);
      expect(card.cover, same(b));
    });

    test('sem capa nenhuma o card cai no mapa do corpo', () {
      final a = _ex('Agachamento', 'Quadríceps', pattern: 'agachamento', image: null);
      final card = StudentRoutineCard.build(_routine([_item(a, 0)]), [a], null);
      expect(card.cover, isNull);
      expect(card.groups, contains('Quadríceps'));
    });

    test('tempo soma execução e descanso; biset descansa uma vez por volta', () {
      expect(StudentRoutineCard.estimateMinutes(_routine([_item(_ex('Supino', 'Peitoral maior'), 0)]).exercises), 5);
      final a = _item(_ex('A', 'Peitoral maior'), 0, sets: 4, rest: 90, circuit: 'c');
      final b = _item(_ex('B', 'Latíssimo do dorso'), 1, sets: 4, rest: 90, circuit: 'c');
      expect(StudentRoutineCard.estimateMinutes([a, b]), 10);
    });

    for (final (rir, expected) in [('1', 'forte'), ('2–3', 'moderada'), ('4', 'leve')]) {
      test('intensidade pelo RIR $rir', () {
        expect(StudentRoutineCard.intensity([_item(_ex('A', 'Peitoral maior'), 0, rir: rir)]), expected);
      });
    }

    test('sem RIR não há intensidade', () {
      expect(StudentRoutineCard.intensity([_item(_ex('A', 'Peitoral maior'), 0)]), isNull);
    });
  });

  test('CircuitLayout: letras por circuito e voltas pelo maior número de séries', () {
    final items = [(null, 3), ('first', 3), ('first', 4), ('second', 2), ('second', 2), ('second', 2)];
    final slots = CircuitLayout.forItems(items, (x) => x.$1, (x) => x.$2);
    expect(slots[0], isNull);
    expect(slots.skip(1).map((x) => x!.label), ['A1', 'A2', 'B1', 'B2', 'B3']);
    expect(slots[1]!.title, 'Biset A');
    expect(slots[1]!.roundsText, '4 voltas');
    expect(slots[3]!.title, 'Triset B');
    expect(slots[2]!.cssClass, 'is-circuit circuit-last');
    expect(slots[4]!.cssClass, 'is-circuit');
  });

  test('todo tipo de série tem descrição', () {
    expect(SetTypes.all.every((t) => SetTypes.description(t.value)?.trim().isNotEmpty ?? false), isTrue);
  });
}
