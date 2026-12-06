// Portados de TrainSetTests.cs e TrainExerciseActionsTests.cs do APP. A regra do
// `Train.razor` mora no TrainController, então a maior parte roda direto nele (sem
// tela); alguns casos sobem a TrainPage inteira.
import 'package:clutch/api/api_result.dart';
import 'package:clutch/api/training_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/train/train_controller.dart';
import 'package:clutch/pages/train/train_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/training/active_workout_state.dart';
import 'package:clutch/training/rest_notifier_native.dart';
import 'package:clutch/training/training_models.dart';
import 'package:clutch/training/workout_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _routineId = 'r1';
var _seq = 0;
String _id() => 'id-${_seq++}';

Map<String, dynamic> _planned(
  int n, {
  int? reps = 10,
  double? load = 40,
  String type = 'normal',
  int? rest,
  int? duration,
}) => {
  'id': _id(),
  'setNumber': n,
  'targetReps': reps,
  'targetLoad': load,
  'setType': type,
  'restSeconds': rest,
  'targetDurationSeconds': duration,
};

Map<String, dynamic> _ex(
  String name,
  List<Map<String, dynamic>> sets, {
  String? exerciseId,
  int order = 0,
  String tracking = ExerciseTracking.weightReps,
  String? circuitId,
}) => {
  'id': _id(),
  'exerciseId': exerciseId ?? _id(),
  'exerciseName': name,
  'sortOrder': order,
  'trackingType': tracking,
  'sets': sets,
  'circuitId': circuitId,
};

Map<String, dynamic> _routine(List<Map<String, dynamic>> exercises, {bool readOnly = false, String? ownerId}) => {
  'id': _routineId,
  'name': 'Treino A',
  'exercises': exercises,
  'isReadOnly': readOnly,
  'ownerId': ownerId,
};

/// Rotina com um exercício e uma série prescrita, com ou sem descanso.
Map<String, dynamic> _bench({int? rest = 90}) => _routine([
  _ex('Supino reto', [_planned(1, rest: rest)]),
]);

Map<String, dynamic> _twoExercises() => _routine([
  _ex('Supino reto', [_planned(1)]),
  _ex('Remada', [_planned(1, load: 30)], order: 1),
]);

/// Biset de duas voltas: A1 com 30 s prescritos, A2 com 90 s.
Map<String, dynamic> _circuit() => _routine([
  _ex('Supino reto', [_planned(1, rest: 30), _planned(2, rest: 30)], circuitId: 'c1'),
  _ex('Remada curvada', [_planned(1, rest: 90), _planned(2, rest: 90)], circuitId: 'c1', order: 1),
]);

Map<String, dynamic> _plank({int? target = 60}) => _routine([
  _ex('Prancha', [_planned(1, reps: null, load: null, duration: target)], tracking: ExerciseTracking.duration),
]);

const _rosca = Exercise(id: 'rosca', name: 'Rosca direta', muscleGroup: 'Bíceps', equipment: 'Halteres');
const _flexao = Exercise(id: 'flexao', name: 'Flexão', muscleGroup: 'Peito', trackingType: ExerciseTracking.repsOnly);

class _FakeApi implements TrainingApi {
  _FakeApi(this.routine, {this.lastSets = const []});
  final Map<String, dynamic> routine;
  final List<LastExerciseSets> lastSets;
  CreateCompletedSessionRequest? sent;

  @override
  Future<ApiResult<List<Exercise>>> listExercises([String? muscleGroup]) async => const ApiResult.ok([_rosca, _flexao]);

  @override
  Future<ApiResult<RoutineView>> getRoutine(String routineId) async => ApiResult.ok(RoutineView.fromJson(routine));

  @override
  Future<ApiResult<WorkoutSession>> getLastSession(String routineId) async => const ApiResult.ok(null);

  @override
  Future<ApiResult<List<LastExerciseSets>>> getLastSetsByExercise(String routineId) async => ApiResult.ok(lastSets);

  @override
  Future<ApiResult<List<RoutineProgression>>> getProgressionByRoutine({
    String? studentId,
    DateTime? from,
    DateTime? to,
  }) async => const ApiResult.ok([]);

  @override
  Future<ApiResult<WorkoutSession>> createCompletedSession(CreateCompletedSessionRequest request) async {
    sent = request;
    return ApiResult.ok(
      WorkoutSession.fromJson({
        'id': 's1',
        'ownerId': 'me',
        'routineId': _routineId,
        'exercises': [],
        'newAchievements': [],
      }),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifier implements RestNotifier {
  final calls = <DateTime?>[];
  @override
  void setRestEnd(DateTime? endAt, String exerciseName) => calls.add(endAt);
}

class _Harness {
  _Harness(Map<String, dynamic> routine, {List<LastExerciseSets> lastSets = const []})
    : api = _FakeApi(routine, lastSets: lastSets);

  final _FakeApi api;
  final workout = ActiveWorkoutState(MemoryWorkoutDraftStore());
  final notifier = _Notifier();
  final asked = <String>[];
  final navigated = <String>[];
  bool answer = true;
  DateTime clock = DateTime.utc(2026, 11, 20, 10);
  late final TrainController c = TrainController(
    routineId: _routineId,
    api: api,
    workout: workout,
    restNotifier: notifier,
    haptics: const SilentHapticAlert(),
    confirm: (title, message, {confirm = 'Confirmar', cancel = 'Cancelar'}) async {
      asked.add(message);
      return answer;
    },
    navigate: navigated.add,
    currentUserId: 'me',
    muted: false,
    now: () => clock,
  );

  DraftExercise get first => c.draft!.exercises.first;
  DraftSet set(int exercise, int index) => c.draft!.exercises[exercise].sets[index];
  String get blockTitle => c.blockTitle(c.currentBlock(c.blocks())!);

  Future<void> record(int exercise, int index) => c.recordSet(c.draft!.exercises[exercise], set(exercise, index));
  Future<void> unrecord(int exercise, int index) => c.unrecordSet(c.draft!.exercises[exercise], set(exercise, index));
}

Future<_Harness> _load(Map<String, dynamic> routine, {List<LastExerciseSets> lastSets = const []}) async {
  final h = _Harness(routine, lastSets: lastSets);
  addTearDown(h.c.dispose);
  await h.c.load();
  return h;
}

Future<void> _complete(_Harness h, {int effort = 5}) async {
  await h.c.tryComplete();
  h.c.setEffort(effort);
  await h.c.submitCompletion();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('séries', () {
    test('a carga vem da última vez do exercício em qualquer plano', () async {
      final h = await _load(
        _routine([
          _ex('Supino reto', [_planned(1, load: null)], exerciseId: 'sup'),
        ]),
        lastSets: [
          LastExerciseSets('sup', DateTime.utc(2026, 11, 18), const [
            PerformedSet(id: 'p', setNumber: 1, usedWeight: 62.5, performedReps: 8),
          ]),
        ],
      );
      expect(h.set(0, 0).weight, 62.5);
    });

    test('marcar a série inicia o descanso prescrito', () async {
      final h = await _load(_bench(rest: 90));
      expect(h.c.restRemaining(), isNull);
      await h.record(0, 0);
      expect(h.c.restRemaining(), 90);
    });

    test('série sem descanso prescrito não inicia cronômetro', () async {
      final h = await _load(_bench(rest: null));
      await h.record(0, 0);
      expect(h.c.activeRest, isNull);
    });

    test('desmarcar a série para o descanso', () async {
      final h = await _load(_bench(rest: 90));
      await h.record(0, 0);
      await h.unrecord(0, 0);
      expect(h.c.activeRest, isNull);
    });

    test('outra série troca o descanso e a anterior deixa de ser dona dele', () async {
      final h = await _load(
        _routine([
          _ex('Supino reto', [_planned(1, rest: 90), _planned(2, rest: 30)]),
        ]),
      );
      await h.record(0, 0);
      expect(TrainingFormat.restSeconds(h.c.restRemaining()!), '1:30');
      await h.record(0, 1);
      expect(TrainingFormat.restSeconds(h.c.restRemaining()!), '0:30');
      await h.unrecord(0, 0);
      expect(h.c.activeRest, isNotNull);
    });

    test('o aviso nativo segue o descanso e termina com o treino', () async {
      final h = await _load(_bench(rest: 90));
      await h.record(0, 0);
      expect(h.notifier.calls, [h.clock.add(const Duration(seconds: 90))]);
      await _complete(h);
      expect(h.notifier.calls.last, isNull);
      expect(h.c.activeRest, isNull);
    });

    test('silenciado não agenda o aviso', () async {
      final h = await _load(_bench(rest: 90));
      h.c.toggleMuted();
      await h.record(0, 0);
      expect(h.notifier.calls.whereType<DateTime>(), isEmpty);
    });

    test('exercício concluído reabre para desfazer e depois o treino segue', () async {
      final h = await _load(_twoExercises());
      await h.record(0, 0);
      expect(h.blockTitle, 'Remada');

      h.c.openBlock(h.c.blocks().first);
      expect(h.blockTitle, 'Supino reto');
      expect(h.c.currentBlock(h.c.blocks())!.done, isTrue);

      await h.unrecord(0, 0);
      expect(h.c.currentBlock(h.c.blocks())!.done, isFalse);
      await h.record(0, 0);
      expect(h.blockTitle, 'Remada');
    });

    test('no biset, registrar leva a tela ao próximo exercício', () async {
      final h = await _load(_circuit());
      await h.record(0, 0);
      expect(h.c.scrollToExercise, h.c.draft!.exercises[1].localId);
      final slot = h.c.blocks().single.slot!;
      expect(h.c.isNextInCircuit(slot, h.c.draft!.exercises[1]), isTrue);
    });

    test('no circuito, o descanso só começa quando a volta fecha', () async {
      final h = await _load(_circuit());
      final block = h.c.blocks().single;
      expect(h.c.blockTitle(block), contains('Biset A'));
      expect([for (final i in block.items) i.$2!.label], ['A1', 'A2']);

      await h.record(0, 0);
      expect(h.c.activeRest, isNull);
      await h.record(1, 0);
      expect(TrainingFormat.restSeconds(h.c.restRemaining()!), '1:30');
      expect(h.c.completedRounds('c1'), 1);
      expect(h.c.isNextInCircuit(h.c.blocks().single.slot!, h.first), isTrue);
    });

    test('série cronometrada vazia usa a meta, nunca zero', () async {
      final h = await _load(_plank());
      h.set(0, 0).durationSeconds = null;
      await h.record(0, 0);
      expect(h.set(0, 0).recorded, isTrue);
      expect(h.set(0, 0).durationSeconds, 60);
    });

    test('sem meta nem histórico, pede o tempo', () async {
      final h = await _load(_plank(target: null));
      h.set(0, 0).durationSeconds = null;
      await h.record(0, 0);
      expect(h.set(0, 0).recorded, isFalse);
      expect(h.c.timeMissing, same(h.set(0, 0)));
    });

    test('a primeira partida do cronômetro prepara e conta do zero', () async {
      final h = await _load(_plank());
      final s = h.set(0, 0);
      await h.c.toggleStopwatch(s, 60);
      expect(h.c.prepRemaining(s), TrainController.prepSeconds);
      h.clock = h.clock.add(const Duration(seconds: TrainController.prepSeconds + 3));
      expect(h.c.elapsedFor(s), 3);
    });

    test('só um cronômetro corre por vez', () async {
      final h = await _load(
        _routine([
          _ex('Prancha', [
            _planned(1, reps: null, load: null, duration: 60),
            _planned(2, reps: null, load: null, duration: 60),
          ], tracking: ExerciseTracking.duration),
        ]),
      );
      await h.c.toggleStopwatch(h.set(0, 0), 60);
      expect(h.c.isTiming(h.set(0, 0)), isTrue);
      expect(h.c.isTiming(h.set(0, 1)), isFalse);
    });

    test('a última vez aparece e tocar copia para a série', () async {
      final h = await _load(
        _routine([
          _ex('Supino reto', [_planned(1)], exerciseId: 'sup'),
        ]),
        lastSets: [
          LastExerciseSets('sup', DateTime.utc(2026, 11, 10, 12), const [
            PerformedSet(id: 'p', setNumber: 1, usedWeight: 40, performedReps: 10),
          ]),
        ],
      );
      final last = h.c.lastTime(h.first, 0)!;
      expect(TrainController.mark(last.set.usedWeight, last.set.performedReps, null, true, false), '40 kg × 10');
      await h.c.setWeight(h.set(0, 0), '30');
      await h.c.copyLast(h.set(0, 0), last.set);
      expect(h.set(0, 0).weight, 40);
    });

    test('sem histórico, o fim mostra as primeiras marcas', () async {
      final h = await _load(_bench(rest: null));
      await h.c.setWeight(h.set(0, 0), '45');
      await h.record(0, 0);
      expect(h.c.hasHistory, isFalse);
      expect(h.c.records().single.text, '45 kg × 10');
    });

    test('mudar o método da série fica registrado na série', () async {
      final h = await _load(_bench());
      await h.c.setSetMethod(h.set(0, 0), 'dropset');
      expect(h.set(0, 0).setType, 'dropset');
    });
  });

  group('conclusão', () {
    test('sem série registrada, o retorno mostra a validação', () async {
      final h = await _load(_bench());
      await h.c.tryComplete();
      expect(h.c.showFeedbackPrompt, isTrue);
      expect(h.c.error, contains('Registre ao menos uma série'));
    });

    test('menos da metade das séries pergunta antes', () async {
      final h = await _load(
        _routine([
          _ex('Supino reto', [for (var n = 1; n <= 4; n++) _planned(n)]),
        ]),
      );
      h.answer = false;
      await h.record(0, 0);
      await h.c.tryComplete();
      expect(h.asked.last, 'Faltam 3 séries. Concluir assim mesmo?');
      expect(h.c.showFeedbackPrompt, isFalse);
    });

    test('mudar o descanso pergunta se mantém', () async {
      final h = await _load(_bench(rest: 90));
      await h.c.changeRestSeconds(h.first, '45');
      await h.record(0, 0);
      await h.c.tryComplete();
      expect(h.c.showRestPrompt, isTrue);
      await h.c.finishPending(keepRestChanges: true);
      expect(h.c.showFeedbackPrompt, isTrue);
      h.c.setEffort(6);
      await h.c.submitCompletion();
      expect(h.api.sent!.restChanges!.single.restSeconds, 45);
    });

    test('carga alterada oferece atualizar a rotina; feito como planejado, não', () async {
      final changed = await _load(_bench(rest: null));
      await changed.c.setWeight(changed.set(0, 0), '42,5');
      await changed.record(0, 0);
      await changed.c.tryComplete();
      expect(changed.c.showFinishPrompt, isTrue);

      final planned = await _load(_bench(rest: null));
      await planned.record(0, 0);
      await planned.c.tryComplete();
      expect(planned.c.showFinishPrompt, isFalse);
      expect(planned.c.showFeedbackPrompt, isTrue);
    });

    test('treino do aluno conduzido pelo personal salva e volta ao início', () async {
      final h = await _load(
        _routine([
          _ex('Supino reto', [_planned(1)]),
        ], ownerId: 'aluno'),
      );
      await h.record(0, 0);
      await _complete(h);
      expect(h.navigated, ['/inicio']);
      expect(h.workout.hasActiveWorkout, isFalse);
    });

    test('o rascunho só some depois que a API aceitou', () async {
      final h = await _load(_bench(rest: null));
      await h.record(0, 0);
      await h.c.tryComplete();
      expect(h.workout.hasActiveWorkout, isTrue);
      h.c.setEffort(7);
      await h.c.submitCompletion();
      expect(h.api.sent!.perceivedEffort, 7);
      expect(h.c.finished, isTrue);
      expect(h.workout.hasActiveWorkout, isFalse);
    });

    test('rotina clínica somente leitura não roda', () async {
      final h = await _load(
        _routine([
          _ex('Supino reto', [_planned(1)]),
        ], readOnly: true),
      );
      expect(h.c.readOnlyBlocked, isTrue);
      expect(h.c.draft, isNull);
    });

    test('outro treino em andamento bloqueia este', () async {
      final h = _Harness(_bench());
      addTearDown(h.c.dispose);
      await h.workout.start(
        WorkoutDraft(routineId: 'outro', routineName: 'Treino B', startedAt: DateTime.now().toUtc()),
      );
      await h.c.load();
      expect(h.c.blockedByOtherWorkout?.routineName, 'Treino B');
    });

    for (final (kg, expected) in [
      (80, null),
      (150, null),
      (400, '2 motos'),
      (700, 'uma vaca'),
      (1100, 'um carro popular'),
      (1800, 'um hipopótamo'),
      (9000, '2 elefantes'),
    ]) {
      test('equivalência de $kg kg', () => expect(TrainController.equivalence(kg.toDouble()), expected));
    }
  });

  group('ações do exercício', () {
    test('troca do dia diz qual item do plano substituiu', () async {
      final h = await _load(_bench());
      await h.c.chooseExercise(_rosca, swapTarget: h.first);
      await h.record(0, 0);
      final item = h.workout.toRequest(false)!.exercises.single;
      expect(item.exerciseId, 'rosca');
      expect(item.routineExerciseId, isNull);
      expect(item.replacesRoutineExerciseId, isNotNull);
    });

    test('voltar para o original restaura o item do plano e a carga', () async {
      final h = await _load(_bench());
      await h.c.chooseExercise(_flexao, swapTarget: h.first);
      expect(h.set(0, 0).weight, isNull);
      await h.c.revertSwap(h.first);
      expect(h.first.exerciseName, 'Supino reto');
      expect(h.set(0, 0).weight, 40);
      await h.record(0, 0);
      final item = h.workout.toRequest(false)!.exercises.single;
      expect(item.routineExerciseId, isNotNull);
      expect(item.replacesRoutineExerciseId, isNull);
    });

    test('pular hoje manda o item sem séries', () async {
      final h = await _load(_bench());
      await h.record(0, 0);
      await h.c.toggleSkip(h.first);
      final item = h.workout.toRequest(false)!.exercises.single;
      expect(item.skipped, isTrue);
      expect(item.sets, isEmpty);
    });

    test('trocar mantém séries, cargas e descanso e só desmarca', () async {
      final h = await _load(_bench(rest: 90));
      await h.record(0, 0);
      expect(h.c.activeRest, isNotNull);
      await h.c.chooseExercise(_rosca, swapTarget: h.first);
      expect(h.c.activeRest, isNull, reason: 'o descanso era do exercício que saiu');
      expect(h.first.sets, hasLength(1));
      expect(h.set(0, 0).recorded, isFalse);
      expect(h.set(0, 0).weight, 40);
      await h.record(0, 0);
      expect(TrainingFormat.restSeconds(h.c.restRemaining()!), '1:30');
    });

    test('criar e desfazer circuito durante o treino', () async {
      final h = await _load(_bench());
      await h.c.chooseExercise(_rosca);
      await h.c.joinCircuit(h.first, h.c.draft!.exercises[1]);
      expect(h.blockTitle, contains('Biset A'));
      await h.c.undoCircuit(h.first);
      expect(h.c.blocks(), hasLength(2));
      expect(h.blockTitle, 'Supino reto');
    });

    test('adicionar exercício pede para atualizar a rotina ao concluir', () async {
      final h = await _load(_bench(rest: null));
      await h.c.chooseExercise(_rosca);
      await h.record(0, 0);
      await h.c.tryComplete();
      expect(h.c.showFinishPrompt, isTrue);
    });
  });

  group('tela', () {
    Future<_FakeApi> pump(WidgetTester tester, Map<String, dynamic> routine) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final store = MemorySessionStore()
        ..stored = StoredSession('A', 'R', AuthUser(id: 'me', email: 'a@a', username: 'Maria', role: 'student'));
      final auth = AuthState(store);
      await auth.initialize();
      final api = _FakeApi(routine);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: auth),
            ChangeNotifierProvider(create: (_) => ActiveWorkoutState(MemoryWorkoutDraftStore())),
            Provider<RestNotifier>.value(value: const NoRestNotifier()),
            Provider<HapticAlert>.value(value: const SilentHapticAlert()),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: Scaffold(
              body: TrainPage(routineId: _routineId, api: api),
            ),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      return api;
    }

    // Desmonta a tela: o relógio de 1 s para junto.
    Future<void> unmount(WidgetTester tester) => tester.pumpWidget(const SizedBox());

    testWidgets('marcar, concluir com esforço e ver o resumo', (tester) async {
      final api = await pump(tester, _bench(rest: 90));
      expect(find.text('Treino A'), findsOneWidget);
      expect(find.text('SÉRIE 1 DE 1'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Marcar série como concluída'));
      await tester.pump();
      expect(find.text('1:30'), findsOneWidget, reason: 'descanso flutuante');

      await tester.ensureVisible(find.text('Concluir treino'));
      await tester.tap(find.text('Concluir treino'));
      await tester.pump();
      expect(find.text('Como foi o treino?'), findsOneWidget);

      await tester.tap(find.text('7'));
      await tester.pump();
      await tester.ensureVisible(find.text('Concluir treino').last);
      await tester.pump();
      await tester.tap(find.text('Concluir treino').last);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(api.sent?.perceivedEffort, 7);
      expect(find.text('Exercícios feitos'), findsOneWidget);
      expect(find.text('Compartilhar'), findsOneWidget);
      expect(find.text('Ir para o início'), findsOneWidget);
      expect(find.text('1:30'), findsNothing, reason: 'o descanso acaba com o treino');
      await unmount(tester);
    });

    testWidgets('rotina somente leitura mostra o aviso', (tester) async {
      await pump(
        tester,
        _routine([
          _ex('Supino reto', [_planned(1)]),
        ], readOnly: true),
      );
      expect(find.text('Treino somente para leitura'), findsOneWidget);
      expect(find.bySemanticsLabel('Marcar série como concluída'), findsNothing);
      await unmount(tester);
    });

    testWidgets('excluir exercício pede confirmação mesmo sem série', (tester) async {
      await pump(tester, _bench());
      await tester.tap(find.byTooltip('Ações do exercício'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir exercício'));
      await tester.pump();
      expect(find.text('Confirma a exclusão de '), findsNothing);
      expect(find.textContaining('desta sessão?', findRichText: true), findsOneWidget);
      expect(find.text('Supino reto'), findsWidgets, reason: 'o exercício continua até confirmar');
      await unmount(tester);
    });
  });
}
