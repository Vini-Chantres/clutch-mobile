import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/plans/plans_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/training/training_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

/// `DateOnly.DayNumber` do .NET: dias desde 01/01/0001.
int _dayNumber(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(1, 1, 1)).inDays;

String _dm(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

const _squat = Exercise(id: 'squat', name: 'Agachamento', muscleGroup: 'Pernas', equipment: 'Barra');

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  test('data da temporada vem do DayNumber e só em plano "Temporada · "', () {
    expect(seasonRoutineDate('Temporada · Hipertrofia', 730119), DateTime(2000, 1, 1)); // DateOnly(2000,1,1).DayNumber
    expect(seasonRoutineDate('Temporada · Hipertrofia', _dayNumber(DateTime(2026, 12, 15))), DateTime(2026, 12, 15));
    expect(seasonRoutineDate('Temporada · Hipertrofia', 2), isNull); // ordem comum
    expect(seasonRoutineDate('Hipertrofia', 739599), isNull);
    expect(seasonSessionTitle('Ter 15/12 · Força máxima'), 'Força máxima');
    expect(seasonSessionTitle('Treino A'), 'Treino A');
  });

  testWidgets('temporada sai da lista comum e mostra uma semana por vez', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = DateTime(today.year, today.month, today.day - (today.weekday - 1));
    final nextMonday = DateTime(monday.year, monday.month, monday.day + 7);
    Map<String, Object?> routine(String id, String name, int order) => {
          'id': id,
          'name': name,
          'sortOrder': order,
          'exercises': [
            {'id': 'e$id', 'exerciseId': 'squat', 'exerciseName': 'Agachamento', 'sortOrder': 0},
          ],
        };
    final plans = [
      {'id': 'fixo', 'name': 'Hipertrofia', 'ownerId': 'eu', 'startDate': '2026-01-01T00:00:00Z', 'active': true, 'workoutsPerWeek': 3},
      {'id': 'temp', 'name': 'Temporada · Hipertrofia', 'ownerId': 'eu', 'startDate': '2026-01-01T00:00:00Z', 'active': true, 'workoutsPerWeek': 3},
    ];
    final full = {
      'fixo': {...plans[0], 'createdById': 'eu', 'routines': [routine('a', 'Treino A', 0)]},
      'temp': {
        ...plans[1],
        'createdById': 'eu',
        'routines': [
          routine('s1', 'Seg ${_dm(monday)} · Força máxima', _dayNumber(monday)),
          routine('s2', 'Seg ${_dm(nextMonday)} · Potência', _dayNumber(nextMonday)),
        ],
      },
    };
    final mock = MockClient((req) async => switch (req.url.path) {
          '/api/workout-plans' => _ok(plans),
          '/api/workout-plans/fixo' => _ok(full['fixo']),
          '/api/workout-plans/temp' => _ok(full['temp']),
          '/api/workout-sessions/mine' => _ok([
              {'id': 'w1', 'routineId': 's1', 'status': 'completed', 'endedAt': monday.toUtc().toIso8601String()},
            ]),
          // Endurance da temporada: treino agendado no calendário, na mesma faixa da semana.
          '/api/endurance/calendar' => _ok({
              'ownerId': 'eu',
              'from': _iso(monday),
              'to': _iso(monday),
              'workouts': [
                {'id': 'r1', 'ownerId': 'eu', 'date': _iso(monday), 'orderInDay': 0, 'sport': 'run', 'name': 'Rodagem Z2', 'status': 'planned', 'version': 1},
              ],
              'activities': [],
              'canEdit': false,
            }),
          _ => _ok(null),
        });

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final base = Uri.parse('http://api.test/');
    final store = MemorySessionStore()
      ..stored = StoredSession('A', 'R', AuthUser(id: 'eu', email: 'a@a', username: 'Aluno', role: 'student'));
    final auth = AuthState(store);
    await auth.initialize();
    final api = ApiClient(
        baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs), billing: BillingGate(), client: mock);
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
      child: MaterialApp.router(
        theme: buildTheme(Brightness.dark),
        routerConfig: GoRouter(routes: [
          GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: SingleChildScrollView(child: StudentRoutineList(catalog: [_squat])))),
        ]),
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Temporada'), findsOneWidget);
    expect(find.text('Ver temporada ›'), findsOneWidget);
    expect(find.text('Meus treinos'), findsOneWidget);
    expect(find.textContaining('Treino A ·', findRichText: true), findsWidgets); // a rotina comum continua na lista
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);
    expect(find.text('${_dm(monday)} – ${_dm(sunday)}'), findsOneWidget);
    // Faixa da semana: só o símbolo; o nome fica na dica e no rótulo de acessibilidade.
    expect(find.byTooltip('Força máxima'), findsOneWidget); // sem o "Seg dd/MM · "
    expect(find.bySemanticsLabel('Força máxima · feito'), findsOneWidget);
    expect(find.byTooltip('Rodagem Z2'), findsOneWidget);
    expect(find.bySemanticsLabel('Descanso'), findsNWidgets(6));
    expect(find.byTooltip('Potência'), findsNothing);

    await tester.tap(find.byTooltip('Próxima semana'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byTooltip('Potência'), findsOneWidget);
    expect(find.byTooltip('Força máxima'), findsNothing);
    expect(find.bySemanticsLabel('Potência · a fazer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
