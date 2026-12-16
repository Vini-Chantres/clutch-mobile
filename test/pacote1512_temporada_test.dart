import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/season_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/plan_builder/plan_builder.dart';
import 'package:clutch/pages/season/season_trainings.dart';
import 'package:clutch/season/season_session_routine.dart';
import 'package:clutch/season/season_training_models.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/training/training_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Pacote 15/12: a sessão de musculação da temporada no montador da Biblioteca e a opção de levar
// as trocas para as próximas semanas da modalidade.

const _catalog = [
  Exercise(id: 'e1', name: 'Agachamento No Smith', muscleGroup: 'Pernas'),
  Exercise(id: 'e2', name: 'Leg Press Horizontal', muscleGroup: 'Pernas'),
];

Map<String, Object?> _session({Map<String, Object?>? routine}) => {
  'key': '8|musc|0',
  'week': 8,
  'modalityId': 'musc',
  'modalityIndex': 0,
  'day': 1,
  'date': '2026-12-22',
  'title': 'Força geral',
  'quality': false,
  'gym': true,
  'phase': 'Base',
  'status': 'draft',
  'edited': false,
  'moved': false,
  'fromWeek': null,
  'released': false,
  'note': null,
  'load': 100,
  'exercises': [
    {'exerciseId': 'e2', 'name': 'Leg Press Horizontal', 'pattern': 'agachar', 'patternName': 'Agachar', 'sets': 3, 'reps': '8–12', 'rir': 2, 'percent1Rm': 70, 'targetKg': 120.0},
    {'exerciseId': null, 'name': 'Prancha', 'pattern': 'core', 'patternName': 'Core', 'sets': 2, 'reps': '30 s', 'rir': 1, 'percent1Rm': null, 'targetKg': null},
  ],
  'blocks': null,
  'routine': routine,
};

void main() {
  group('ponte sessão ↔ montador', () {
    test('reps: faixa, número só e texto sem número', () {
      expect(SeasonSessionRoutine.reps('8–12'), (8, 12));
      expect(SeasonSessionRoutine.reps('8-12'), (8, 12));
      expect(SeasonSessionRoutine.reps('6'), (6, null));
      expect(SeasonSessionRoutine.reps('10–10'), (10, null));
      expect(SeasonSessionRoutine.reps('até a falha'), (null, null));
    });

    test('gerado vira uma rotina só com os exercícios do catálogo e a carga fixa', () {
      final s = SeasonTrainingSession.fromJson(_session());
      final plan = SeasonSessionRoutine.toPlan(s.title, null, s.exercises!, _catalog);
      final routine = plan.routines.single;
      expect(plan.name, 'Força geral');
      expect(routine.exercises, hasLength(1), reason: 'a prancha não tem exercício do catálogo');
      final ex = routine.exercises.single;
      expect(ex.exerciseId, 'e2');
      expect(ex.exerciseName, 'Leg Press Horizontal');
      expect(ex.sets.map((x) => x.setNumber), [1, 2, 3]);
      expect(ex.sets.first.targetReps, 8);
      expect(ex.sets.first.targetRepsMax, 12);
      expect(ex.sets.first.targetLoad, 120.0);
      expect(ex.sets.first.rir, '2');
    });

    test('rotina gravada volta inteira ao montador', () {
      final s = SeasonTrainingSession.fromJson(_session(routine: {
        'name': 'Força geral',
        'notes': 'Foco na técnica',
        'exercises': [
          {
            'exerciseId': 'e1',
            'notes': null,
            'circuitId': null,
            'combinationType': null,
            'exerciseMethod': 'drop',
            'methodParams': null,
            'sets': [
              {'setNumber': 1, 'targetReps': 15, 'targetLoad': 40, 'setType': 'warmup', 'rir': null},
              {'setNumber': 2, 'targetReps': 6, 'targetRepsMax': 8, 'targetLoad': 80, 'setType': 'normal', 'rir': '1', 'restSeconds': 120},
            ],
          },
        ],
      }));
      expect(s.routine, isNotNull);
      final ex = SeasonSessionRoutine.toPlan(s.title, s.routine, s.exercises!, _catalog).routines.single.exercises.single;
      expect(ex.exerciseName, 'Agachamento No Smith');
      expect(ex.exerciseMethod, 'drop');
      expect(ex.sets.map((x) => x.setType), ['warmup', 'normal']);
      expect(ex.sets.last.restSeconds, 120);
    });

    test('resumo ignora o aquecimento e lê reps e RIR da 1ª série de trabalho', () {
      const routine = RoutineInput(name: 'Força geral', exercises: [
        RoutineExerciseInput(exerciseId: 'e1', sets: [
          PlannedSetInput(setNumber: 1, targetReps: 15, setType: 'warmup'),
          PlannedSetInput(setNumber: 2, targetReps: 6, targetRepsMax: 8, setType: 'normal', rir: '1–2'),
          PlannedSetInput(setNumber: 3, targetReps: 6, targetRepsMax: 8, setType: 'normal', rir: '1–2'),
        ]),
        RoutineExerciseInput(exerciseId: 'e2', sets: [PlannedSetInput(setNumber: 1, targetReps: 10, setType: 'warmup')]),
      ]);
      final summary = SeasonSessionRoutine.summary(routine, _catalog);
      expect(summary.first.name, 'Agachamento No Smith');
      expect(summary.first.sets, 2);
      expect(summary.first.reps, '6–8');
      expect(summary.first.rir, 1);
      expect(summary.last.sets, 1, reason: 'sem série de trabalho, conta todas');
      expect(summary.last.reps, '10');
      expect(summary.last.rir, 0);
    });
  });

  testWidgets('montar → usar este treino → aprovar envia a rotina e as trocas', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic>? saved;
    final mock = MockClient((r) async {
      Object? data;
      if (r.url.path.endsWith('/api/exercises')) {
        data = [
          for (final e in _catalog) {'id': e.id, 'name': e.name, 'muscleGroup': e.muscleGroup},
        ];
      } else if (r.method == 'PUT' && r.url.path.endsWith('/trainings/sessions')) {
        saved = jsonDecode(r.body) as Map<String, dynamic>;
        data = {
          'seasonId': 's1', 'week': 8, 'weeks': 12, 'start': '2026-12-21', 'end': '2026-12-27', 'phase': 'base', 'phaseName': 'Base',
          'light': false, 'approvalMode': 'week', 'due': '2026-12-18', 'plannedLoad': 0, 'generatedLoad': 0, 'pending': 0, 'approved': 1,
          'raceDays': <int>[], 'canManage': true, 'sessions': <Object?>[],
        };
      }
      return http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});
    });
    final base = Uri.parse('http://api.test/');
    final store = MemorySessionStore()..stored = StoredSession('A', 'R', AuthUser(id: '9', email: 'a@a', username: 'Conta', role: 'personal'));
    final auth = AuthState(store);
    await auth.initialize();
    final api = ApiClient(baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs), billing: BillingGate(), client: mock);
    final session = SeasonTrainingSession.fromJson(_session());
    Object? closed;
    await tester.pumpWidget(Provider.value(
      value: api,
      child: MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => closed = await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => Scaffold(
                    body: SingleChildScrollView(
                      child: SeasonSessionEditor(
                        api: SeasonApi(api),
                        seasonId: 's1',
                        session: session,
                        weekStart: DateTime(2026, 12, 21),
                        modalityName: 'Musculação',
                      ),
                    ),
                  ),
                )),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('3 × 8–12 · RIR 2 · 120 kg'), findsOneWidget);
    await tester.tap(find.text('Montar treino'));
    await tester.pumpAndSettle();

    // Montador numa rotina só: sem nome do plano, frequência, nem adicionar ou remover rotina.
    expect(find.byType(PlanBuilder), findsOneWidget);
    expect(find.text('Treino: Força geral'), findsOneWidget);
    expect(find.text('‹ Voltar à sessão'), findsOneWidget);
    expect(find.text('Nome do plano'), findsNothing);
    expect(find.text('Treinos por semana'), findsNothing);
    expect(find.text('Adicionar rotina'), findsNothing);
    expect(find.bySemanticsLabel('Remover rotina'), findsNothing);

    final use = find.text('Usar este treino');
    await tester.ensureVisible(use);
    await tester.pumpAndSettle();
    await tester.tap(use);
    await tester.pumpAndSettle();

    expect(find.byType(PlanBuilder), findsNothing);
    expect(find.text('Treino montado. Salve o rascunho ou aprove para gravar.'), findsOneWidget);
    expect(find.textContaining('também nas próximas semanas de Musculação'), findsOneWidget);
    expect(find.text('Editar treino'), findsOneWidget);
    expect(find.text('3 × 8–12 · RIR 2'), findsOneWidget, reason: 'resumo da rotina montada, sem a carga do %');

    final approve = find.text('Aprovar');
    await tester.ensureVisible(approve);
    await tester.pumpAndSettle();
    await tester.tap(approve);
    await tester.pumpAndSettle();

    final content = saved!['content'] as Map<String, dynamic>;
    expect(saved!['action'], 'approve');
    expect(saved!['applySwapsToNextWeeks'], isTrue);
    expect(saved!.containsKey('swaps'), isFalse);
    expect(content['exercises'], isNull);
    final routine = content['routine'] as Map<String, dynamic>;
    expect(routine['name'], 'Força geral');
    final ex = (routine['exercises'] as List).single as Map<String, dynamic>;
    expect(ex['exerciseId'], 'e2');
    expect(ex.containsKey('id'), isFalse, reason: 'formato de criação, sem Ids');
    final sets = ex['sets'] as List;
    expect(sets, hasLength(3));
    expect(sets.first, containsPair('targetReps', 8));
    expect(sets.first, containsPair('targetRepsMax', 12));
    expect(sets.first, containsPair('targetLoad', 120.0));
    expect(sets.first, containsPair('rir', '2'));
    expect(closed, isA<SeasonTrainingWeek>());
    expect(tester.takeException(), isNull);
  });
}
