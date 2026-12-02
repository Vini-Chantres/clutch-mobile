import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/training/achievement_models.dart';
import 'package:clutch/training/training_methods.dart';
import 'package:clutch/training/training_models.dart';
import 'package:clutch/widgets/training/exercise_instructions.dart';
import 'package:clutch/widgets/training/exercise_picker.dart';
import 'package:clutch/widgets/training/muscle_body_map.dart';
import 'package:clutch/widgets/training/plate_art.dart';
import 'package:clutch/widgets/training/set_method_help.dart';
import 'package:clutch/widgets/training/text_highlight.dart';
import 'package:clutch/widgets/training/training_kind_tabs.dart';
import 'package:clutch/widgets/training/volume_chart.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, Widget child, {double width = 360}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ));
  await tester.pump(const Duration(seconds: 2));
}

Exercise _ex(String id, String name, String group,
        {String? equipment, String? target, List<String>? secondary, String tracking = ExerciseTracking.weightReps}) =>
    Exercise(
        id: id,
        name: name,
        muscleGroup: group,
        equipment: equipment,
        target: target,
        secondaryMuscles: secondary,
        trackingType: tracking);

final _catalog = [
  _ex('1', 'Supino reto', 'Peitoral maior', equipment: 'Barra', target: 'Peitoral maior', secondary: ['Tríceps braquial']),
  _ex('2', 'Crucifixo', 'Peitoral maior', equipment: 'Halter', target: 'Peitoral maior'),
  _ex('3', 'Rosca direta', 'Bíceps braquial', equipment: 'Barra'),
  _ex('4', 'Supino inclinado', 'Peitoral (porção clavicular)', equipment: 'Barra', target: 'Peitoral maior',
      secondary: ['Tríceps braquial']),
  _ex('5', 'Agachamento', 'Quadríceps', equipment: 'Barra'),
];

WorkoutPlan _plan() => WorkoutPlan.fromJson({
      'id': 'p1',
      'name': 'Plano',
      'ownerId': 'o',
      'createdById': 'o',
      'startDate': '2026-11-01T00:00:00Z',
      'active': true,
      'workoutsPerWeek': 2,
      'routines': [
        for (final (i, ids) in [
          ['1', '3'],
          ['5', '2'],
        ].indexed)
          {
            'id': 'r$i',
            'name': 'Treino ${'AB'[i]}',
            'sortOrder': i,
            'exercises': [
              for (final id in ids)
                {
                  'id': 'x$id',
                  'exerciseId': id,
                  'exerciseName': _catalog.firstWhere((e) => e.id == id).name,
                  'muscleGroup': _catalog.firstWhere((e) => e.id == id).muscleGroup,
                  'sets': [
                    for (var s = 1; s <= 4; s++) {'id': 's$id$s', 'setNumber': s, 'targetReps': 10},
                  ],
                },
            ],
          },
      ],
    });

Achievement _ach(String code, double kg, {bool unlocked = false, double current = 0, double target = 10, String unit = 'treinos'}) =>
    Achievement(
      code: code,
      family: 'f',
      title: code,
      description: '',
      current: current,
      target: target,
      unit: unit,
      unlocked: unlocked,
      unlockedAt: unlocked ? DateTime(2026, 11, 1) : null,
      weightKg: kg,
    );

void main() {
  group('SetMethodHelp', () {
    testWidgets('abre um balão pequeno e fecha tocando na página', (tester) async {
      await _pump(tester, const Center(child: SetMethodHelp(value: 'dropset')));
      final barriers = find.byType(ModalBarrier).evaluate().length;
      await tester.tap(find.bySemanticsLabel('Entender o método Drop set'));
      await tester.pump();
      // Não é modal: nenhuma barreira nova por cima da página.
      expect(find.byType(ModalBarrier), findsNWidgets(barriers));
      expect(find.text('Drop set'), findsOneWidget);
      expect(find.textContaining('reduza a carga'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Fechar explicação'));
      await tester.pump();
      expect(find.textContaining('reduza a carga'), findsNothing);
    });

    testWidgets('método do exercício e combinação explicam o que são e como fazer', (tester) async {
      for (final key in [
        ...TrainingMethods.exerciseMethods.where((m) => m.key != 'retas').map((m) => m.key),
        ...TrainingMethods.combinations.map((c) => c.key),
      ]) {
        expect(TrainingMethods.explain(key), isNotNull, reason: key);
        expect(TrainingMethods.explain(key)!.trim(), isNotEmpty, reason: key);
      }
      final method = TrainingMethods.exerciseMethod('pir_cresc')!;
      await _pump(
          tester,
          Center(
            child: SetMethodHelp(
                label: method.label,
                description: TrainingMethods.explain(method.key),
                howTo: method.studentText,
                alignStart: true),
          ));
      expect(find.text('PIRÂMIDE CRESCENTE'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Entender o método Pirâmide crescente'));
      await tester.pump();
      expect(find.textContaining('ganha carga a cada série'), findsOneWidget);
      expect(find.textContaining('Como fazer:', findRichText: true), findsOneWidget);
    });
  });

  group('ExercisePicker', () {
    test('busca sem acento por nome ou grupo', () {
      expect(ExercisePicker.filtered(_catalog, 'biceps').map((e) => e.id), ['3']);
      expect(ExercisePicker.filtered(_catalog, '  SUPINO ').map((e) => e.id), ['1', '4']);
      expect(ExercisePicker.filtered(_catalog, ''), hasLength(5));
    });

    test('na troca: mesmo grupo (mais parecido antes), mesmo equipamento, o resto', () {
      final sections = ExercisePicker.sections(_catalog, _catalog[0], '');
      expect(sections.map((s) => s.title), [
        'Mesmo grupo muscular · Peitoral maior',
        'Mesmo equipamento · Barra',
      ]);
      expect(sections[0].items.map((e) => e.id), ['2']);
      // Mesmo equipamento em ordem de nome: Agachamento, Rosca direta, Supino inclinado.
      expect(sections[1].items.map((e) => e.id), ['5', '3', '4']);
      final crucifixo = ExercisePicker.sections(_catalog, _catalog[1], '');
      expect(crucifixo.map((s) => s.title).last, 'Outros exercícios');
      // Supino inclinado não é do mesmo grupo; Supino reto é, e vem antes por parecer mais.
      expect(crucifixo.first.items.map((e) => e.id), ['1']);
      expect(ExercisePicker.sections(_catalog, null, 'zzz'), isEmpty);
    });

    testWidgets('filtra ao digitar e devolve o escolhido', (tester) async {
      Exercise? chosen;
      await _pump(
          tester,
          SizedBox(
            height: 700,
            child: ExercisePicker(catalog: _catalog, onChoose: (e) => chosen = e, onCancel: () {}),
          ));
      expect(find.text('Adicionar exercício'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'agacha');
      await tester.pump();
      expect(find.text('Supino reto'), findsNothing);
      await tester.tap(find.text('Agachamento'));
      expect(chosen?.id, '5');
    });
  });

  testWidgets('TextHighlight marca o trecho ignorando acento', (tester) async {
    await _pump(tester, const TextHighlight(text: 'Glúteo máximo', query: 'gluteo'));
    final rich = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(rich.children!.map((s) => (s as TextSpan).text), ['', 'Glúteo', ' máximo']);
  });

  testWidgets('TrainingKindTabs avisa só quando muda', (tester) async {
    final calls = <bool>[];
    await _pump(tester, TrainingKindTabs(endurance: false, enduranceChanged: calls.add));
    await tester.tap(find.text('Musculação'));
    await tester.tap(find.text('Endurance'));
    expect(calls, [true]);
  });

  group('MuscleBodyMap', () {
    test('acende pelo termo e pelo termo exato', () {
      final peito = bodyRegions.firstWhere((r) => r.id == 'frente-peitoral-esquerdo');
      final dorsal = bodyRegions.firstWhere((r) => r.id == 'costas-latissimo-direito');
      expect(MuscleBodyMap.matches('Peitoral maior', peito), isTrue);
      expect(MuscleBodyMap.matches('Costas', dorsal), isTrue);
      expect(MuscleBodyMap.matches('Costas (parte alta)', dorsal), isFalse);
      expect(bodyRegions, hasLength(70));
    });

    test('o toque acha a região e o espelho cai do outro lado', () {
      expect(MuscleBodyMap.regionAt(const Offset(370, 220)), 'frente-peitoral-esquerdo');
      expect(MuscleBodyMap.regionAt(const Offset(2 * 418 - 370, 220)), 'frente-peitoral-direito');
      expect(MuscleBodyMap.regionAt(const Offset(5, 5)), isNull);
    });

    testWidgets('interativo devolve a região tocada', (tester) async {
      String? tapped;
      await _pump(tester, MuscleBodyMap(muscleGroups: const ['Peito'], regionSelected: (id) => tapped = id));
      final box = tester.getRect(find.byType(MuscleBodyMap));
      final scale = box.width / 1448;
      await tester.tapAt(box.topLeft + const Offset(370, 220) * scale);
      expect(tapped, 'frente-peitoral-esquerdo');
    });
  });

  group('VolumeChart', () {
    test('topo e passo do eixo', () {
      expect(VolumeChart.niceTop(4), (2.0, 6.0));
      expect(VolumeChart.niceTop(20), (5.0, 25.0));
      expect(VolumeChart.niceTop(0), (2.0, 4.0));
      expect(VolumeChart.status(const VolumeGoal('Peito', 10, 20), 8), 'below');
      expect(VolumeChart.status(const VolumeGoal('Peito', 10, 20), 22), 'above');
      expect(VolumeChart.status(null, 22), isNull);
    });

    testWidgets('cabe em 360 px, detalha o grupo e edita metas', (tester) async {
      List<VolumeGoal>? goals;
      await _pump(
          tester,
          VolumeChart(
            plan: _plan(),
            catalog: _catalog,
            sessions: const [],
            canEditGoals: true,
            onGoalsChanged: (g) => goals = g,
          ));
      expect(tester.takeException(), isNull);
      expect(find.text('Séries semanais por grupo'), findsOneWidget);
      expect(find.text('Plano inteiro'), findsOneWidget);

      await tester.tap(find.text('Metas por grupo'));
      await tester.pump();
      await tester.ensureVisible(find.text('Preencher com sugestão 10–20'));
      await tester.tap(find.text('Preencher com sugestão 10–20'));
      expect(goals!.every((g) => g.min == 10 && g.max == 20), isTrue);
      expect(goals!.map((g) => g.group), contains('Peito'));

      await tester.ensureVisible(find.text('Peito ›', findRichText: true).first);
      await tester.tap(find.text('Peito ›', findRichText: true).first);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('De onde vêm as séries'), findsOneWidget);
      expect(find.text('← Todos os grupos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('PlateArt', () {
    test('textos de progresso e do que falta', () {
      expect(PlateArt.progress(_ach('a', 5, current: 1840, target: 10000, unit: 'kg')), '1.840/10.000 kg');
      expect(PlateArt.progress(_ach('a', 5, current: 10, target: 25)), '10/25');
      expect(PlateArt.progress(_ach('a', 5, target: 1, unlocked: true)), '1/1');
      expect(PlateArt.left(_ach('a', 5, current: 3, target: 4, unit: 'semanas')), 'falta 1 semana');
      expect(PlateArt.left(_ach('a', 5, current: 1, target: 5, unit: 'exercícios')), 'faltam 4 exercícios');
      expect(PlateArt.left(_ach('a', 5, current: 8160, target: 10000, unit: 'kg')), 'faltam 1.840 kg');
      expect(PlateArt.kg(2.5), '2,5');
      expect(PlateArt.barTotal([_ach('a', 5, unlocked: true), _ach('b', 10)]), 30);
    });

    test('a mais pesada fica junto da trava', () {
      final list = PlateArt.loaded([_ach('a', 5, unlocked: true), _ach('b', 20, unlocked: true), _ach('c', 10)]);
      expect(list.map((a) => a.code), ['b', 'a']);
      final pos = PlateArt.positions(list);
      expect(pos['b'], 258 - 21);
      expect(pos['a'], 258 - 22.5 - 12);
    });

    testWidgets('anilha, molde, verso e barra desenham sem erro', (tester) async {
      final all = [
        _ach('sessions-1', 20, unlocked: true),
        _ach('pr-1', 10, unlocked: true),
        _ach('sessions-50', 5, current: 20, target: 50),
        _ach('lift-100', 2.5),
      ];
      await _pump(
          tester,
          Column(children: [
            const Wrap(children: [
              Plate(code: 'sessions-1', kg: 20, progress: 1, earned: true),
              Plate(code: 'sessions-50', kg: 5, progress: .4, earned: false),
              Plate(code: 'lift-100', kg: 2.5, progress: 0, earned: false),
            ]),
            Plate(code: 'pr-1', kg: 10, progress: 1, earned: true, back: (name: 'Ana Souza', date: DateTime(2026, 11, 3), title: 'Primeiro PR')),
            BarCard(achievements: all, entering: 'pr-1', fromKg: 60),
          ]));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(find.text('2 de 4\nanilhas'), findsOneWidget);
      expect(find.textContaining('80', findRichText: true), findsOneWidget);
      final svg = PlateArt.plateSvg('sessions-50', 5, .4, false, buildTheme(Brightness.dark).extension()!);
      expect(svg, isNot(contains('class=')));
      expect(svg, isNot(contains('var(--')));
    });
  });

  testWidgets('ExerciseInstructions mostra etiquetas e passos sem API', (tester) async {
    await _pump(
        tester,
        SizedBox(
          height: 700,
          child: ExerciseInstructions(
            exercise: const Exercise(
              id: '1',
              name: 'Supino reto',
              bodyPart: 'Peito',
              equipment: 'Barra',
              target: 'Peitoral maior',
              secondaryMuscles: ['Tríceps braquial', 'Barra'],
              instructionSteps: ['Deite no banco.', 'Desça a barra.'],
            ),
            onClose: () {},
          ),
        ));
    expect(find.text('Supino reto'), findsOneWidget);
    expect(find.text('Barra'), findsOneWidget);
    expect(find.text('Desça a barra.'), findsOneWidget);
    expect(find.bySemanticsLabel('Imagem padrão de Supino reto'), findsOneWidget);
    expect(find.text('Enviar meu vídeo'), findsNothing);
  });
}
