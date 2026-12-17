import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/endurance/endurance_models.dart' hide EnduranceActivityPage;
import 'package:clutch/pages/endurance/endurance_activity_page.dart';
import 'package:clutch/pages/endurance/endurance_calendar_tab.dart';
import 'package:clutch/pages/endurance/endurance_connections_tab.dart';
import 'package:clutch/pages/endurance/endurance_hub.dart';
import 'package:clutch/pages/endurance/endurance_page.dart';
import 'package:clutch/pages/endurance/endurance_zones_tab.dart';
import 'package:clutch/pages/progress/history_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

T _parse<T>(Map<String, Object?> j, T Function(Map<String, dynamic>) f) => f(jsonDecode(jsonEncode(j)) as Map<String, dynamic>);

Map<String, Object?> _thresholds() => {
      'id': 't1', 'ownerId': '1', 'sport': 'run', 'effectiveFrom': '2026-11-01', 'thresholdSpeed': 4.0, 'ftp': 250,
      'criticalSwimSpeed': 1.25, 'source': 'manual', 'createdAt': '2026-11-01T10:00:00Z',
      'zones': {'power': [55, 75, 90, 105], 'heartRate': [81, 89, 94, 100], 'pace': [78, 88, 95, 100], 'css': [85, 92, 97, 102]},
    };

Map<String, Object?> _workout(String id, String date, {String status = 'planned', String? activity}) => {
      'id': id, 'ownerId': '1', 'date': date, 'orderInDay': 0, 'sport': 'run', 'name': 'Rodagem $id', 'status': status,
      'estimatedDurationSeconds': 3600, 'estimatedDistanceMeters': 10000, 'estimatedLoad': 60.4,
      'completedActivityId': activity, 'profile': const [],
    };

Map<String, Object?> _activity(String id, String date, {String? scheduled}) => {
      'id': id, 'ownerId': '1', 'localDate': date, 'startedAt': '${date}T09:00:00Z', 'sport': 'run', 'name': 'Corrida $id',
      'elapsedSeconds': 3500, 'movingSeconds': 3400, 'distanceMeters': 9800, 'avgSpeed': 2.88, 'avgHeartRate': 150,
      'load': 58, 'scheduledWorkoutId': scheduled, 'durationCompliance': 94,
    };

void main() {
  group('regras do hub', () {
    test('zonas: limiar, faixas e CSS', () {
      final t = _parse(_thresholds(), EnduranceThresholds.fromJson);
      expect(ZoneText.label('ride'), 'FTP');
      expect(ZoneText.threshold('ride', 250), '250');
      expect(ZoneText.threshold('run', 4), '4:10');
      expect(ZoneText.percent('ride', t, 1), '< 55%');
      expect(ZoneText.percent('ride', t, 3), '75–90%');
      expect(ZoneText.range('ride', t, 5), '> 262 W'); // 262,5 arredonda para o par, como o Math.Round
      // Ritmo: mais rápido = menor; Z2 vai do pace a 88% ao pace a 78%.
      expect(ZoneText.range('run', t, 2), '4:44–5:21/km');
      expect(ZoneText.css('6:00', '2:50'), 95);
      expect(ZoneText.css('2:50', '6:00'), isNull);
    });

    test('rota /endurance: biblioteca, aluno e o resto', () {
      expect(EndurancePage.redirectFor('biblioteca', null, ''), '/biblioteca-treinos/endurance');
      expect(EndurancePage.redirectFor(null, null, ''), '/treinos/endurance/calendario');
      expect(EndurancePage.redirectFor('conexoes', null, 'concluir=x'), '/treinos/endurance/conexoes?concluir=x');
      expect(EndurancePage.redirectFor('zonas', 'a1', ''), isNull);
    });

    test('relógios: última sincronização', () {
      final now = DateTime(2026, 12, 8, 12);
      expect(EnduranceConnectionsTab.syncText(null, now), 'ainda não');
      expect(EnduranceConnectionsTab.syncText(now.subtract(const Duration(seconds: 10)), now), 'agora');
      expect(EnduranceConnectionsTab.syncText(now.subtract(const Duration(minutes: 5)), now), 'há 5 min');
      expect(EnduranceConnectionsTab.syncText(now.subtract(const Duration(days: 3)), now), 'há 3 d');
    });

    test('calendário: semana e mês inteiros de segunda a domingo', () {
      final w = calendarRange(DateTime(2026, 12, 9), false);
      expect((w.from, w.to), (DateTime(2026, 12, 7), DateTime(2026, 12, 13)));
      final m = calendarRange(DateTime(2026, 12, 9), true);
      expect((m.from, m.to), (DateTime(2026, 11, 30), DateTime(2027, 1, 3)));
    });

    test('envio ao relógio: texto do status', () {
      final w = _parse(_workout('w1', '2026-12-30'), ScheduledWorkout.fromJson);
      final now = DateTime(2026, 12, 8);
      expect(WatchActions.text(w, const EnduranceWatch(true, false, null, null, false), now), contains('desligado'));
      expect(WatchActions.text(w, const EnduranceWatch(true, true, null, null, false), now), contains('16/12'));
      expect(WatchActions.text(w, const EnduranceWatch(true, true, 'sent', null, true), now), startsWith('No relógio'));
    });
  });

  group('telas em 390 px', () {
    Future<List<http.Request>> pump(WidgetTester tester, http.Response Function(http.Request) handler, Widget page) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final calls = <http.Request>[];
      final mock = MockClient((r) async {
        calls.add(r);
        return handler(r);
      });
      final base = Uri.parse('http://api.test/');
      final store = MemorySessionStore()
        ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Maria', role: 'student'));
      final auth = AuthState(store);
      await auth.initialize();
      final api = ApiClient(
          baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
          billing: BillingGate(), client: mock);
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
        child: MaterialApp.router(
          theme: buildTheme(Brightness.dark),
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, _) => Scaffold(body: page)),
            GoRoute(path: '/endurance/atividades/:id', builder: (_, s) => Scaffold(body: Text('atividade ${s.pathParameters['id']}'))),
          ]),
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return calls;
    }

    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});
    http.Response raw(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode(data)), 200, headers: {'content-type': 'application/json'});
    http.Response fail() => http.Response.bytes(utf8.encode(jsonEncode({'error': 'Não encontrado.'})), 404,
        headers: {'content-type': 'application/json'});

    testWidgets('calendário da semana: hoje, carga e dias', (tester) async {
      final calls = await pump(
        tester,
        (r) => switch (r.url.path) {
          '/api/endurance/calendar' => ok({
              'ownerId': '1', 'from': '2026-12-07', 'to': '2026-12-13', 'canEdit': true,
              'workouts': [_workout('w1', '2026-12-08'), _workout('w2', '2026-12-07', status: 'completed', activity: 'a1')],
              'activities': [_activity('a1', '2026-12-07', scheduled: 'w2'), _activity('a2', '2026-12-10')],
            }),
          '/api/endurance/scheduled/w1' => ok({
              ..._workout('w1', '2026-12-08'),
              'canEdit': true,
              'watch': {'connected': false, 'sendEnabled': false, 'inWindow': true},
              'structure': {'sport': 'run', 'items': const []},
            }),
          _ => fail(),
        },
        SingleChildScrollView(child: EnduranceCalendarTab(today: DateTime(2026, 12, 8))),
      );
      expect(calls.first.url.queryParameters, {'from': '2026-12-07', 'to': '2026-12-13'});
      expect(find.text('07/12 – 13/12'), findsOneWidget);
      expect(find.text('HOJE'), findsOneWidget);
      expect(find.text('Iniciar no app'), findsOneWidget);
      expect(find.text('Conectar relógio'), findsOneWidget);
      expect(find.text('Registrar sessão'), findsNothing);
      expect(find.text('Sem planejado'), findsOneWidget);
      expect(find.text('Adicionar'), findsNWidgets(7));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Mês'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('dezembro 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // Periodização, fase 4 (CA4.1): treino "Outro" (coletivo, luta, raquete) registra minutos + esforço.
    testWidgets('sessão livre: treino Outro de hoje vira atividade com minutos e esforço', (tester) async {
      final other = {..._workout('w1', '2026-12-08'), 'sport': 'other', 'name': 'Técnico-tático'};
      final calls = await pump(
        tester,
        (r) => switch (r.url.path) {
          '/api/endurance/calendar' => ok({
              'ownerId': '1', 'from': '2026-12-07', 'to': '2026-12-13', 'canEdit': true, 'workouts': [other], 'activities': const [],
            }),
          '/api/endurance/scheduled/w1' => ok({
              ...other,
              'canEdit': true,
              'watch': {'connected': false, 'sendEnabled': false, 'inWindow': true},
              'structure': {'sport': 'other', 'items': const []},
            }),
          '/api/endurance/activities/recorded' => ok({'activityId': 'a9', 'duplicate': false, 'linkedScheduledWorkoutId': 'w1'}),
          _ => fail(),
        },
        SingleChildScrollView(child: EnduranceCalendarTab(today: DateTime(2026, 12, 8))),
      );
      await tester.tap(find.text('Registrar sessão'));
      await tester.pump();
      await tester.ensureVisible(find.text('Registrar'));
      await tester.tap(find.text('Registrar'));
      await tester.pump();
      expect(find.textContaining('Informe os minutos'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '75');
      await tester.ensureVisible(find.text('Registrar'));
      await tester.tap(find.text('Registrar'));
      await tester.pump();
      expect(find.textContaining('Marque o esforço'), findsOneWidget);

      await tester.ensureVisible(find.text('7'));
      await tester.tap(find.text('7'));
      await tester.pump();
      await tester.ensureVisible(find.text('Registrar'));
      await tester.tap(find.text('Registrar'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final sent = calls.singleWhere((r) => r.url.path == '/api/endurance/activities/recorded');
      final body = jsonDecode(sent.body) as Map<String, dynamic>;
      expect(
        [body['scheduledWorkoutId'], body['sport'], body['elapsedSeconds'], body['movingSeconds'], body['rpe'], body['points']],
        ['w1', 'other', 4500, 4500, 7, const []],
      );
      expect(find.text('Sessão registrada. Ela conta na carga da semana.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hub sem cabeçalho troca de aba localmente', (tester) async {
      await pump(
        tester,
        (r) => switch (r.url.path) {
          '/api/endurance/calendar' => ok({'ownerId': '1', 'from': '2026-12-07', 'to': '2026-12-13', 'workouts': const [], 'activities': const []}),
          '/api/endurance/activities' => ok({'items': [_activity('a2', '2026-12-10')], 'nextCursor': null}),
          _ => fail(),
        },
        const SingleChildScrollView(child: EnduranceHub(heading: false)),
      );
      expect(find.text('Endurance'), findsNothing);
      expect(find.text('Descanso'), findsNWidgets(7));
      await tester.tap(find.text('Atividades'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Corrida a2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('atividade: números, gráfico, voltas e "como foi"', (tester) async {
      final calls = await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/endurance/activities/a1') => ok({
              'summary': _activity('a1', '2026-12-07', scheduled: 'w2'),
              'loadMethod': 'pace', 'normalizedPower': null, 'timeInZones': [600, 1200, 900, 600, 100],
              'isOwner': true, 'canEdit': true, 'hasRawFile': true, 'rpe': 6,
              'planned': _workout('w2', '2026-12-07', status: 'completed', activity: 'a1'),
              'compliance': {'duration': 94, 'distance': 98, 'load': 96},
              'laps': [
                {'index': 0, 'elapsedSeconds': 1700, 'movingSeconds': 1690, 'distanceMeters': 5000, 'avgSpeed': 2.96, 'avgHeartRate': 148},
                {'index': 1, 'elapsedSeconds': 1800, 'movingSeconds': 0, 'distanceMeters': 4800, 'avgSpeed': 2.8, 'isRest': true},
              ],
            }),
          ('GET', '/api/endurance/activities/a1/streams') => raw({
              't': [0, 600, 1200, 1800], 'hr': [120, 140, 150, null], 'spd': [2.8, 3.0, 2.9, 2.7], 'pwr': [null, null, null, null],
              'cad': const [], 'alt': [10, 12, 15, 11], 'dist': const [],
              'lat': [null, -23.5, -23.51, null], 'lng': [null, -46.6, -46.61, null],
            }),
          ('PATCH', '/api/endurance/activities/a1') => ok({
              'summary': _activity('a1', '2026-12-07'), 'loadMethod': 'pace', 'isOwner': true, 'rpe': 8,
            }),
          _ => fail(),
        },
        const EnduranceActivityPage(id: 'a1'),
      );
      expect(find.text('Corrida a1'), findsOneWidget);
      expect(find.text('PACE MÉDIO'), findsOneWidget);
      expect(find.text('Rodagem w2'), findsOneWidget);
      expect(find.text('Altitude'), findsOneWidget);
      expect(find.text('Potência'), findsOneWidget); // só o cabeçalho das voltas: sem potência, sem chip
      expect(find.text('Percurso'), findsOneWidget);
      expect(find.text('Tempo em zona'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tapAt(tester.getCenter(find.bySemanticsLabel(RegExp('ao longo da atividade'))));
      await tester.pump();
      expect(find.textContaining('FC '), findsWidgets);

      await tester.drag(find.byType(ListView), const Offset(0, -2200));
      await tester.pump();
      await tester.tap(find.text('8'));
      await tester.tap(find.text('Salvar'));
      await tester.pump(const Duration(milliseconds: 300));
      final patch = calls.singleWhere((c) => c.method == 'PATCH');
      expect(jsonDecode(patch.body)['rpe'], 8);
      expect(find.text('Salvo.'), findsOneWidget);
    });

    testWidgets('atividade: etapa por etapa com o planejado e o feito', (tester) async {
      Map<String, Object?> step(String kind) =>
          {'type': 'step', 'id': kind, 'kind': kind, 'duration': {'type': 'time', 'value': 600}};
      await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/endurance/activities/a1') => ok({
              'summary': _activity('a1', '2026-12-07', scheduled: 'w2'), 'loadMethod': 'pace', 'isOwner': true,
              'planned': _workout('w2', '2026-12-07', status: 'completed', activity: 'a1'),
              'laps': [
                {'index': 0, 'elapsedSeconds': 600, 'movingSeconds': 600, 'distanceMeters': 1500, 'avgSpeed': 2.5, 'avgHeartRate': 141},
              ],
              'steps': [
                {'index': 0, 'step': step('warmup'), 'lapIndex': 0},
                {'index': 1, 'step': step('cooldown'), 'lapIndex': null},
              ],
              'stepsMatched': true,
            }),
          ('GET', '/api/endurance/activities/a1/streams') => raw({'t': [0, 600], 'dist': const []}),
          _ => fail(),
        },
        const EnduranceActivityPage(id: 'a1'),
      );
      expect(find.text('O que foi feito'), findsOneWidget);
      expect(find.text('1 de 2 etapas'), findsOneWidget);
      expect(find.text('Aquecimento'), findsOneWidget);
      expect(find.text('Não feita'), findsOneWidget);
      expect(find.textContaining('141'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    test('atividade: o voltar leva o profissional ao histórico do aluno', () {
      EnduranceActivityDetail detail(bool owner) => EnduranceActivityDetail.fromJson(
          jsonDecode(jsonEncode({'summary': _activity('a1', '2026-12-07'), 'isOwner': owner})) as Map<String, dynamic>);
      expect(backHref(detail(true), 'personal'), '/endurance/atividades');
      expect(backHref(detail(false), 'personal'), '/alunos/1/historico?tipo=endurance');
      expect(backHref(detail(false), 'nutritionist'), '/pacientes/1/historico?tipo=endurance');
      expect(backHref(detail(false), 'manager'), '/inicio');
    });

    testWidgets('histórico: aba Endurance lista o feito, sem importar', (tester) async {
      final calls = await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/endurance/activities') => ok({'items': [_activity('a9', '2026-12-07')], 'nextCursor': null}),
          _ => fail(),
        },
        const HistoryPage(ownerId: '7', endurance: true),
      );
      expect(find.text('Corrida a9'), findsOneWidget);
      expect(find.text('Importar FIT'), findsNothing);
      expect(calls.single.url.queryParameters['ownerId'], '7');
      expect(tester.takeException(), isNull);
    });

    testWidgets('percurso curto: avisa que o mapa ficou oculto; sem GPS, nada', (tester) async {
      // A API apaga os 200 m das pontas: num percurso curto chegam só nulos.
      for (final (lat, shown) in [(<double?>[null, null, null], true), (null, false)]) {
        await pump(
          tester,
          (r) => switch ((r.method, r.url.path)) {
            ('GET', '/api/endurance/activities/a1') =>
              ok({'summary': _activity('a1', '2026-12-07'), 'loadMethod': 'pace', 'isOwner': true, 'laps': const []}),
            ('GET', '/api/endurance/activities/a1/streams') => raw({
                't': [0, 150, 300], 'hr': [null, null, null], 'spd': [null, null, null], 'pwr': [null, null, null],
                'cad': [null, null, null], 'alt': [null, null, null],
                'dist': [0, 75, 150], 'lat': lat, 'lng': lat,
              }),
            _ => fail(),
          },
          EnduranceActivityPage(key: ValueKey(lat), id: 'a1'),
        );
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pump();
        expect(find.textContaining('Percurso curto'), shown ? findsOneWidget : findsNothing);
        expect(find.text('Percurso'), shown ? findsOneWidget : findsNothing);
      }
    });
  });
}
