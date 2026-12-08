import 'dart:convert';

import 'package:clutch/ai_plan/ai_plan_models.dart';
import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/plan_builder/builder_parts.dart';
import 'package:clutch/pages/plan_builder/plan_builder_model.dart';
import 'package:clutch/pages/plan_builder/plan_manager.dart';
import 'package:clutch/pages/plan_builder/plan_pages.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/training/plan_editing.dart';
import 'package:clutch/training/training_methods.dart';
import 'package:clutch/training/training_models.dart';
import 'package:clutch/widgets/form.dart' show parseDecimal;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Porte de PlanBuilderTests.cs, PlanViewTests.cs e StudentPlansTests.cs. A lógica do montador
// vive no PlanBuilderModel (Dart puro), então a maior parte roda sem UI; as páginas rodam
// com MockClient dentro de um roteador.

const _squat = Exercise(id: 'squat', name: 'Agachamento', muscleGroup: 'Pernas', equipment: 'Barra');
const _bench = Exercise(
  id: 'bench',
  name: 'Supino',
  muscleGroup: 'Peito',
  equipment: 'Halter',
  secondaryMuscles: ['Tríceps'],
  originalName: 'Bench Press',
);

WorkoutPlan _plan({
  String id = 'plan1',
  String name = 'Meu treino',
  String ownerId = 'aluno',
  List<PlannedSet>? sets,
  String routineName = 'Push A',
  Exercise exercise = _squat,
}) =>
    WorkoutPlan(
      id: id,
      name: name,
      ownerId: ownerId,
      ownerName: 'Aluno',
      createdById: 'c',
      startDate: DateTime.utc(2026, 1, 1),
      active: true,
      routines: [
        RoutineView(id: 'r1', name: routineName, sortOrder: 0, exercises: [
          RoutineExerciseView(
            id: 're1',
            exerciseId: exercise.id,
            exerciseName: exercise.name,
            muscleGroup: exercise.muscleGroup,
            sortOrder: 0,
            sets: sets ??
                const [PlannedSet(id: 's1', setNumber: 1, targetReps: 10, targetRepsMax: 12, targetLoad: 40, restSeconds: 60)],
          ),
        ]),
      ],
    );

PlanBuilderModel _model({List<Exercise> catalog = const [_squat, _bench], MyDefault? myDefault}) =>
    PlanBuilderModel(catalog: catalog, myDefault: myDefault);

void main() {
  group('PlanBuilder (modelo)', () {
    test('plano novo começa com uma rotina vazia e o catálogo inteiro', () {
      final m = _model();
      expect(m.name, isEmpty);
      expect(m.routines, hasLength(1));
      expect(m.routines.single.exercises, isEmpty);
      expect(m.filteredCatalog, hasLength(2));
    });

    test('editar pré-preenche nome, exercício e séries; rotinas abrem recolhidas', () {
      final m = _model()..load(_plan());
      expect(m.name, 'Meu treino');
      final ex = m.routines.single.exercises.single;
      expect(m.exerciseName(ex), 'Agachamento');
      final set = ex.sets.single;
      expect((set.targetReps, set.targetRepsMax, set.targetLoad, set.restSeconds), (10, 12, 40.0, 60));
      expect(m.collapsedRoutines, contains(m.routines.single));
      m.toggleRoutine(m.routines.single);
      expect(m.collapsedRoutines, isEmpty);
    });

    test('salvar sem exercício mostra o erro e não devolve rascunho', () {
      final m = _model()
        ..name = 'Plano sem exercício'
        ..routines.single.name = 'Treino A';
      expect(m.save(), isNull);
      expect(m.validationError, 'Dê um nome ao plano e adicione ao menos uma rotina com um exercício.');
    });

    test('treinos por semana fora de 1–7 não salva', () {
      final m = _model()
        ..name = 'P'
        ..routines.single.name = 'A'
        ..toggleExercise(_bench)
        ..workoutsPerWeek = 8;
      expect(m.save(), isNull);
      expect(m.validationError, 'Treinos por semana vai de 1 a 7.');
    });

    test('salvar válido devolve o rascunho certo', () {
      final m = _model()
        ..name = 'Plano A'
        ..routines.single.name = 'Treino A'
        ..toggleExercise(_bench);
      final d = m.save()!;
      expect(d.planId, isNull);
      expect(d.name, 'Plano A');
      expect(d.routines, hasLength(1));
      expect(d.routines.single.exercises.single.exerciseId, 'bench');
    });

    test('observações vão no rascunho e o resumo conta secundário como ½', () {
      final m = _model()
        ..name = 'Plano A'
        ..routines.single.name = 'Treino A'
        ..routines.single.notes = 'Observação da rotina'
        ..toggleExercise(_bench);
      m.routines.single.exercises.single.notes = 'Observação do exercício';
      expect(m.sessionMuscleSummary.map((x) => (x.muscleGroup, x.setCount)), [('Peito', 1.0), ('Tríceps', 0.5)]);
      final d = m.save()!;
      expect(d.routines.single.notes, 'Observação da rotina');
      expect(d.routines.single.exercises.single.notes, 'Observação do exercício');
    });

    test('a busca filtra o catálogo e acha também o nome original em inglês', () {
      final m = _model()..catalogSearch = 'supino';
      expect(m.filteredCatalog.map((x) => x.name), ['Supino']);
      m.catalogSearch = 'bench';
      expect(m.filteredCatalog.map((x) => x.name), ['Supino']);
    });

    test('filtros de equipamento e músculo vêm do catálogo e se combinam', () {
      final m = _model();
      expect(m.equipmentOptions, ['Barra', 'Halter']);
      expect(m.muscleOptions, ['Peito', 'Pernas']);
      m
        ..catalogEquipment = 'Halter'
        ..catalogMuscle = 'Peito';
      expect(m.filteredCatalog.map((x) => x.name), ['Supino']);
    });

    test('série nova herda a linha anterior na hora', () {
      final m = _model()
        ..name = 'Plano A'
        ..routines.single.name = 'Treino A'
        ..toggleExercise(_bench);
      final ex = m.routines.single.exercises.single;
      ex.sets.single
        ..targetReps = 12
        ..targetRepsMax = 15
        ..targetLoad = 30
        ..restSeconds = 60;
      m.addSet(ex);
      final second = ex.sets[1];
      expect((second.setNumber, second.targetReps, second.targetRepsMax, second.targetLoad, second.restSeconds),
          (2, 12, 15, 30.0, 60));
      final sets = m.save()!.routines.single.exercises.single.sets;
      expect(sets, hasLength(2));
      expect(sets[1].targetLoad, 30);
    });

    test('esteira salva duração e velocidade (vírgula ou ponto)', () {
      const treadmill = Exercise(id: 't', name: 'Esteira', muscleGroup: 'Cardio', trackingType: ExerciseTracking.durationSpeed);
      final m = _model(catalog: const [treadmill])
        ..name = 'Cardio'
        ..routines.single.name = 'Esteira'
        ..toggleExercise(treadmill);
      expect(ExerciseTracking.hasSetMethod(treadmill.trackingType), isFalse);
      m.routines.single.exercises.single.sets.single
        ..targetDurationMinutes = 20
        ..targetSpeed = parseDecimal('12,5');
      final set = m.save()!.routines.single.exercises.single.sets.single;
      expect(set.targetDurationSeconds, 1200);
      expect(set.targetSpeed, 12.5);
      expect(parseDecimal('12.5'), 12.5);
    });

    test('trocar oferece parecidos e mantém séries e carga (vai como item novo)', () {
      const frontSquat = Exercise(id: 'front', name: 'Agachamento frontal', muscleGroup: 'Pernas', equipment: 'Barra');
      const row = Exercise(id: 'row', name: 'Remada curvada', muscleGroup: 'Costas', equipment: 'Barra');
      final m = _model(catalog: const [_squat, _bench, frontSquat, row])
        ..load(_plan(sets: const [
          PlannedSet(id: 's1', setNumber: 1, targetReps: 10, targetLoad: 40, restSeconds: 60),
          PlannedSet(id: 's2', setNumber: 2, targetReps: 8, targetLoad: 50, restSeconds: 90),
        ]));
      final routine = m.routines.single;
      final ex = routine.exercises.single;
      m.startSimilar(routine, ex);
      final names = m.similars(routine, _squat).map((s) => s.exercise.name).toList();
      expect(names, contains('Agachamento frontal'));
      expect(names, isNot(contains('Remada curvada')));

      m.swapExercise(ex, frontSquat);
      final saved = m.save()!.routines.single.exercises.single;
      expect(saved.exerciseId, 'front');
      expect(saved.id, isNull);
      expect(saved.sets.map((s) => (s.id, s.targetReps, s.targetLoad, s.restSeconds)),
          [(null, 10, 40.0, 60), (null, 8, 50.0, 90)]);
    });

    test('trocar para peso corporal tira só a carga', () {
      const pushUp = Exercise(id: 'push', name: 'Flexão', muscleGroup: 'Peito', trackingType: ExerciseTracking.repsOnly);
      final m = _model(catalog: const [_bench, pushUp])
        ..name = 'Peito'
        ..routines.single.name = 'Treino A'
        ..toggleExercise(_bench);
      final ex = m.routines.single.exercises.single;
      ex.sets.single
        ..targetReps = 12
        ..targetLoad = 30;
      m.swapExercise(ex, pushUp);
      final set = m.save()!.routines.single.exercises.single.sets.single;
      expect(set.targetReps, 12);
      expect(set.targetLoad, isNull);
    });

    test('catálogo adiciona na rotina ativa; a anterior se recolhe', () {
      final m = _model()..addRoutine();
      m.routines[1].name = 'Treino B';
      m.toggleExercise(_squat);
      expect(m.collapsedRoutines, contains(m.routines[0]));
      expect(m.routines[0].exercises, isEmpty);
      expect(m.routines[1].exercises.single.exerciseId, 'squat');
    });

    test('tocar de novo num exercício escolhido tira da rotina', () {
      final m = _model()..toggleExercise(_squat);
      expect(m.isExerciseSelected('squat'), isTrue);
      m.toggleExercise(_squat);
      expect(m.routines.single.exercises, isEmpty);
      expect(m.isExerciseSelected('squat'), isFalse);
    });

    test('ordem: descer e mover para a posição', () {
      final m = _model()
        ..toggleExercise(_squat)
        ..toggleExercise(_bench);
      final routine = m.routines.single;
      List<String> names() => routine.exercises.map(m.exerciseName).toList();
      expect(PlanBuilderModel.exerciseUnits(routine), hasLength(2));
      PlanBuilderModel.moveUnit(routine, 0, 1);
      expect(names(), ['Supino', 'Agachamento']);
      PlanBuilderModel.moveUnit(routine, 1, 0);
      expect(names(), ['Agachamento', 'Supino']);
      expect(PlanBuilderModel.positionLabel(0, 2), '1º');
      expect(PlanBuilderModel.positionLabel(1, 2), 'Último');
    });

    test('exercício novo já vem no Meu padrão', () {
      final m = _model(myDefault: const MyDefault(4, 6, 8, 120, '1'))..toggleExercise(_squat);
      final sets = m.routines.single.exercises.single.sets;
      expect(sets, hasLength(4));
      expect(sets.every((s) => s.targetReps == 6 && s.rir == '1'), isTrue);
    });

    test('selecionados viram biset e salvam no mesmo circuito', () {
      final m = _model()
        ..name = 'Plano A'
        ..routines.single.name = 'Treino A'
        ..toggleExercise(_squat)
        ..toggleExercise(_bench);
      final routine = m.routines.single;
      for (final ex in routine.exercises) {
        m.toggleCircuitSelection(routine, ex);
      }
      expect(m.circuitSelectionCount(routine), 2);
      m.startCombine(routine, 'biset');
      m.keepValues(m.suggestion!); // "Só combinar"
      final circuits = m.save()!.routines.single.exercises.map((e) => e.circuitId).toSet();
      expect(circuits, hasLength(1));
      expect(circuits.single, isNotNull);
    });

    test('editar preserva os ids para o PUT', () {
      final d = (_model()..load(_plan()))
          .save()!;
      expect(d.planId, 'plan1');
      expect(d.routines.single.id, 'r1');
      expect(d.routines.single.exercises.single.id, 're1');
      expect(d.routines.single.exercises.single.sets.single.id, 's1');
      expect(d.toUpdateRequest().toJson()['routines'][0]['id'], 'r1');
      // Criar a partir do rascunho (clonar/replicar) sai sem nenhum id.
      final created = d.toCreateRoutines().single;
      expect(created.id, isNull);
      expect(created.exercises.single.id, isNull);
      expect(created.exercises.single.sets.single.id, isNull);
    });
  });

  group('PlanManager e histórico de IA', () {
    test('toCreateRequest copia rotinas sem ids', () {
      final r = PlanManagerState.toCreateRequest(_plan(), 'aluno2', 'Meu treino - Cópia', false);
      expect(r.ownerId, 'aluno2');
      expect(r.name, 'Meu treino - Cópia');
      final json = jsonEncode(r.toJson());
      expect(json, isNot(contains('"id"')));
      expect(r.routines.single.exercises.single.sets.single.targetLoad, 40);
    });

    test('AiPlanHistory.generated: só concluídos da parte, do mais novo ao mais antigo', () {
      AiPlanRequestSummary item(String status, String at, {String? plan, String? diet}) => AiPlanRequestSummary.fromJson(
          {'id': at, 'status': status, 'createdAt': at, 'submittedAt': at, 'workoutPlanId': plan, 'dietId': diet});
      final list = [
        item('completed', '2026-11-01T10:00:00Z', plan: 'a'),
        item('failed', '2026-11-05T10:00:00Z', plan: 'b'),
        item('completed', '2026-11-03T10:00:00Z', plan: 'c'),
        item('completed', '2026-11-04T10:00:00Z', diet: 'd'),
      ];
      expect(AiPlanHistory.generated(list, 'training').map((x) => x.workoutPlanId), ['c', 'a']);
      expect(AiPlanHistory.generated(list, 'diet').map((x) => x.dietId), ['d']);
    });
  });

  group('PlanView (página)', () {
    testWidgets('?editar=true abre no montador; somente leitura ignora', (tester) async {
      await _pumpPage(tester, const PlanViewPage(planId: 'plan1', openEditing: true), _api(plan: _planJson()));
      expect(find.text('Editar: Plano A'), findsOneWidget);

      await _pumpPage(tester, const PlanViewPage(planId: 'plan1', openEditing: true),
          _api(plan: _planJson(readOnly: true)));
      expect(find.text('Editar: Plano A'), findsNothing);
      expect(find.text('Plano A'), findsOneWidget);
    });

    testWidgets('rotina abre recolhida com séries por grupo e expande', (tester) async {
      await _pumpPage(tester, const PlanViewPage(planId: 'plan1'), _api(plan: _planJson()), userId: 'aluno', role: 'student');
      expect(find.text('Séries por grupo muscular'), findsOneWidget);
      expect(find.text('Agachamento'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Expandir Push A'));
      await tester.pumpAndSettle();
      expect(find.text('Agachamento'), findsOneWidget);
      expect(find.textContaining('10–12'), findsOneWidget);
    });

    testWidgets('dono treina; personal conduz; gestor e nutricionista não', (tester) async {
      Future<bool> canTrain(String userId, String role) async {
        await _pumpPage(tester, const PlanViewPage(planId: 'plan1'), _api(plan: _planJson()), userId: userId, role: role);
        return find.text('Treinar').evaluate().isNotEmpty;
      }

      expect(await canTrain('aluno', 'student'), isTrue);
      expect(await canTrain('eu', 'personal'), isTrue);
      expect(await canTrain('eu', 'manager'), isFalse);
      expect(await canTrain('eu', 'nutritionist'), isFalse);
      expect(find.text('Editar'), findsNothing); // nutricionista também não edita
      expect(find.text('Aluno: Aluno'), findsOneWidget); // quem não é dono vê de quem é
    });

    testWidgets('Voltar vai para onde o leitor veio', (tester) async {
      Future<void> backFor(String userId, String role, String target, {bool template = false}) async {
        await _pumpPage(tester, const PlanViewPage(planId: 'plan1'), _api(plan: _planJson(template: template)),
            userId: userId, role: role);
        await tester.tap(find.text('Voltar'));
        await tester.pumpAndSettle();
        expect(find.text('rota:$target'), findsOneWidget, reason: role);
      }

      await backFor('aluno', 'student', '/treinos');
      await backFor('eu', 'personal', '/alunos');
      await backFor('eu', 'nutritionist', '/pacientes');
      await backFor('eu', 'personal', '/biblioteca-treinos', template: true);
    });

    testWidgets('erro da API aparece com "Tentar novamente"', (tester) async {
      await _pumpPage(tester, const PlanViewPage(planId: 'plan1'), _api(planError: 'Plano não encontrado.'));
      expect(find.text('Plano não encontrado.'), findsOneWidget);
      expect(find.text('Tentar novamente'), findsOneWidget);
    });

    testWidgets('clonar rotina manda as originais com id e a cópia sem ids', (tester) async {
      final api = _api(plan: _planJson());
      await _pumpPage(tester, const PlanViewPage(planId: 'plan1'), api);
      await tester.tap(find.bySemanticsLabel('Expandir Push A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clonar rotina'));
      await tester.pumpAndSettle();
      final routines = (api.lastPut!['routines'] as List).cast<Map<String, dynamic>>();
      expect(routines.map((r) => r['name']), ['Push A', 'Push A - Cópia']);
      expect(routines[0]['id'], 'r1');
      expect(routines[1].containsKey('id'), isFalse);
      final copiedEx = (routines[1]['exercises'] as List).single as Map<String, dynamic>;
      expect(copiedEx.containsKey('id'), isFalse);
      expect(((copiedEx['sets'] as List).single as Map).containsKey('id'), isFalse);
    });

    testWidgets('salvar com erro mantém o editor aberto', (tester) async {
      final fake = _api(plan: _planJson(), putError: 'Falhou.');
      await _pumpPage(tester, const PlanViewPage(planId: 'plan1', openEditing: true), fake);
      await tester.ensureVisible(find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      expect(fake.lastPut, isNotNull);
      // O aviso fica no topo da página, como no APP.
      await tester.drag(find.byType(ListView).first, const Offset(0, 6000));
      await tester.pumpAndSettle();
      expect(find.text('Falhou.'), findsOneWidget);
      expect(find.text('Editar: Plano A'), findsOneWidget);
    });

    testWidgets('o montador cabe em 390 px sem estouro', (tester) async {
      await _pumpPage(tester, const PlanViewPage(planId: 'plan1', openEditing: true), _api(plan: _planJson()));
      await tester.tap(find.bySemanticsLabel('Expandir Push A'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('StudentPlans (página)', () {
    testWidgets('título com o nome do vínculo aceito; pendente e de outro aluno não contam', (tester) async {
      await _pumpPage(tester, const StudentPlansPage(studentId: 'aluno'), _api(trainerLinks: [
        _link('aluno', 'Outro Nome', 'pending'),
        _link('outro', 'Fulano', 'accepted'),
        _link('aluno', 'Ana Lima', 'accepted'),
      ]));
      expect(find.text('Treinos de Ana Lima'), findsOneWidget);
    });

    testWidgets('sem vínculo aceito fica o título genérico', (tester) async {
      await _pumpPage(tester, const StudentPlansPage(studentId: 'aluno'),
          _api(trainerLinks: [_link('aluno', 'Ana Lima', 'pending')]));
      expect(find.text('Treinos do aluno'), findsOneWidget);
      await tester.tap(find.text('← Voltar'));
      await tester.pumpAndSettle();
      expect(find.text('rota:/alunos'), findsOneWidget);
    });

    testWidgets('personal nomeia o nutricionista cliente', (tester) async {
      await _pumpPage(tester, const StudentPlansPage(studentId: 'nutri'), _api(nutritionistLinks: [
        {'id': 'l', 'status': 'accepted', 'nutritionistId': 'nutri', 'nutritionistName': 'Dra. Paula'},
      ]));
      expect(find.text('Treinos de Dra. Paula'), findsOneWidget);
    });

    testWidgets('nutricionista lê: histórico e progressão, volta para pacientes', (tester) async {
      await _pumpPage(tester, const StudentPlansPage(studentId: 'aluno'),
          _api(patients: [
            {'patientId': 'aluno', 'name': 'Bia', 'patientRole': 'student'},
          ]),
          role: 'nutritionist');
      expect(find.text('Treinos de Bia'), findsOneWidget);
      expect(find.text('Histórico'), findsOneWidget);
      expect(find.text('Progressão'), findsOneWidget);
      await tester.tap(find.text('← Voltar'));
      await tester.pumpAndSettle();
      expect(find.text('rota:/pacientes'), findsOneWidget);
    });

    testWidgets('embutido não tem título nem Voltar', (tester) async {
      await _pumpPage(tester, const StudentPlansPage(studentId: 'aluno', embedded: true),
          _api(trainerLinks: [_link('aluno', 'Ana Lima', 'accepted')]));
      expect(find.text('Treinos de Ana Lima'), findsNothing);
      expect(find.text('← Voltar'), findsNothing);
    });
  });

  test('PlanDraft continua exportado pelo plan_builder.dart', () {
    const d = PlanDraft(null, 'x', []);
    expect(d.toCreateRoutines(), isEmpty);
    expect(PlanExerciseDraft().sets, hasLength(1));
  });
}

// ---------- infraestrutura das páginas ----------

Map<String, dynamic> _link(String studentId, String name, String status) =>
    {'id': 'l-$studentId-$status', 'status': status, 'studentId': studentId, 'studentName': name};

Map<String, dynamic> _planJson({bool readOnly = false, bool template = false}) => {
      'id': 'plan1',
      'name': 'Plano A',
      'ownerId': 'aluno',
      'ownerName': 'Aluno',
      'createdById': 'eu',
      'startDate': '2026-01-01T00:00:00Z',
      'active': true,
      'isReadOnly': readOnly,
      'isTemplate': template,
      'routines': [
        {
          'id': 'r1',
          'name': 'Push A',
          'sortOrder': 0,
          'exercises': [
            {
              'id': 're1',
              'exerciseId': 'squat',
              'exerciseName': 'Agachamento',
              'muscleGroup': 'Pernas',
              'sortOrder': 0,
              'sets': [
                {'id': 's1', 'setNumber': 1, 'targetReps': 10, 'targetRepsMax': 12, 'targetLoad': 40, 'restSeconds': 60},
              ],
            },
          ],
        },
      ],
    };

class _FakeApi {
  _FakeApi(this.handler);
  final Future<http.Response> Function(http.Request) handler;
  Map<String, dynamic>? lastPut;
}

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

http.Response _fail(String message) => http.Response.bytes(
    utf8.encode(jsonEncode({'error': message, 'message': message, 'errors': [message]})), 400,
    headers: {'content-type': 'application/json'});

_FakeApi _api({
  Map<String, dynamic>? plan,
  String? planError,
  String? putError,
  List<Map<String, dynamic>> trainerLinks = const [],
  List<Map<String, dynamic>> nutritionistLinks = const [],
  List<Map<String, dynamic>> patients = const [],
}) {
  late _FakeApi api;
  api = _FakeApi((req) async {
    final path = req.url.path;
    if (req.method == 'PUT' && path == '/api/workout-plans/plan1') {
      api.lastPut = jsonDecode(req.body) as Map<String, dynamic>;
      if (putError != null) return _fail(putError);
      final body = Map<String, dynamic>.of(plan!);
      body['name'] = api.lastPut!['name'];
      body['routines'] = [
        for (final (i, r) in (api.lastPut!['routines'] as List).indexed)
          {...plan['routines'][0] as Map<String, dynamic>, 'id': 'r$i', 'name': (r as Map)['name'], 'sortOrder': i},
      ];
      return _ok(body);
    }
    if (path == '/api/workout-plans/plan1') return planError != null ? _fail(planError) : _ok(plan);
    if (path == '/api/exercises') {
      return _ok([
        {'id': 'squat', 'name': 'Agachamento', 'muscleGroup': 'Pernas', 'equipment': 'Barra'},
        {'id': 'bench', 'name': 'Supino', 'muscleGroup': 'Peito', 'equipment': 'Halter'},
      ]);
    }
    if (path == '/api/trainer-student-links') return _ok(trainerLinks);
    if (path == '/api/personal-nutritionist-links') return _ok(nutritionistLinks);
    if (path == '/api/nutritionist-patient-links/patients') return _ok(patients);
    if (path == '/api/workout-plans') return _ok(const []);
    return http.Response('', 404);
  });
  return api;
}

Future<void> _pumpPage(WidgetTester tester, Widget page, _FakeApi fake,
    {String userId = 'eu', String role = 'personal'}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final base = Uri.parse('http://api.test/');
  final mock = MockClient(fake.handler);
  final store = MemorySessionStore()
    ..stored = StoredSession('A', 'R', AuthUser(id: userId, email: 'p@p', username: 'Eu', role: role));
  final auth = AuthState(store);
  await auth.initialize();
  final api = ApiClient(
      baseUrl: base,
      auth: auth,
      authApi: AuthApi(base, mock),
      language: ExerciseLanguage(prefs),
      billing: BillingGate(),
      client: mock);
  Widget target(GoRouterState s) => Scaffold(body: Text('rota:${s.uri.path}'));
  await tester.pumpWidget(const SizedBox()); // descarta a página anterior (testes em sequência)
  await tester.pumpWidget(MultiProvider(
    providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
    child: MaterialApp.router(
      theme: buildTheme(Brightness.dark),
      routerConfig: GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => Scaffold(body: page)),
        for (final p in ['/treinos', '/alunos', '/pacientes', '/biblioteca-treinos', '/gestao', '/treinar/:id',
          '/pacientes/:id/historico', '/pacientes/:id/evolucao/treinos'])
          GoRoute(path: p, builder: (_, s) => target(s)),
      ]),
    ),
  ));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
