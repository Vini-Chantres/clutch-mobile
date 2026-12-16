import 'dart:async';
import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/endurance/endurance_logic.dart' show parseKm;
import 'package:clutch/endurance/endurance_models.dart';
import 'package:clutch/endurance/run_tracker.dart';
import 'package:clutch/pages/endurance/editor/endurance_editor_page.dart';
import 'package:clutch/pages/endurance/editor/endurance_run_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _ok(Object? data) =>
    http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

Map<String, Object?> _step(String id, String kind, String type, num? value, {int? zone}) => {
      'type': 'step', 'id': id, 'kind': kind, 'duration': {'type': type, 'value': value},
      'target': zone == null ? null : {'metric': 'pace', 'mode': 'zone', 'low': zone, 'high': zone},
    };

Map<String, Object?> _workout({String status = 'planned', bool watch = true}) => {
      'id': 'w1', 'ownerId': '1', 'date': '2026-12-08', 'sport': 'run', 'variant': 'road', 'name': 'Tiros curtos',
      'status': status, 'version': 2, 'canEdit': true,
      'estimatedDurationSeconds': 600, 'estimatedDistanceMeters': 2000,
      'watch': watch ? {'connected': false, 'sendEnabled': false, 'inWindow': false} : null,
      'structure': {
        'sport': 'run', 'variant': 'road',
        'items': [
          _step('s1', 'warmup', 'time', 3, zone: 2),
          {
            'type': 'repeat', 'id': 'r1', 'count': 2, 'skipLastRecovery': true,
            'items': [_step('s2', 'active', 'time', 2, zone: 5), _step('s3', 'recovery', 'time', 2)],
          },
        ],
      },
    };

const _preview = {
  'estimatedDurationSeconds': 2700, 'estimatedDistanceMeters': 7500, 'estimatedLoad': 52.4, 'isPartial': false,
  'steps': 3, 'profile': [{'seconds': 600, 'intensity': 0.7, 'zone': 2}],
};

Future<List<http.Request>> _pump(WidgetTester tester, http.Response Function(http.Request) handler, Widget page) async {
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
    ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Ana', role: 'student'));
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
        GoRoute(path: '/endurance/:rest', builder: (_, s) => Scaffold(body: Text('rota ${s.uri}'))),
        GoRoute(path: '/endurance/atividades/:id', builder: (_, s) => Scaffold(body: Text('rota ${s.uri}'))),
      ]),
    ),
  ));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return calls;
}

/// Traz o widget para o meio da lista (a barra do rodapé cobre a borda de baixo).
Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump();
}

Map<String, dynamic> _body(http.Request r) => jsonDecode(r.body) as Map<String, dynamic>;

void main() {
  test('km digitados aceitam vírgula e ponto (APP ParseKm)', () {
    for (final (text, km) in [('5,3', 5.3), ('5.3', 5.3), (' ,5 ', 0.5), ('10', 10.0), ('abc', null), ('0', null), ('', null), ('1001', null), ('1e3', null)]) {
      expect(parseKm(text), km, reason: text);
    }
  });

  testWidgets('sem GPS: a distância digitada com vírgula vai em metros', (tester) async {
    var now = DateTime(2026, 12, 8, 7);
    final tracker = RunTracker(
      positions: () => StreamController<GpsFix>(onCancel: () async {}).stream,
      keepAwake: (_) async {},
      alert: () {},
      now: () => now,
    );
    final calls = await _pump(tester, (r) => switch (r.url.path) {
          '/api/endurance/activities/recorded' => _ok({'activityId': 'a1', 'duplicate': false}),
          _ => _ok(_workout()),
        }, EnduranceRunPage(id: 'w1', tracker: tracker, now: () => now));
    expect(find.textContaining('Pode bloquear a tela'), findsOneWidget);
    await tester.tap(find.text('Começar'));
    await tester.pump();
    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Finalizar'));
    await tester.pump();
    await tester.tap(find.text('Toque de novo para finalizar'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, '0');
    await tester.pump();
    expect(find.text('Use só números, por exemplo 5,3.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '5,3');
    await tester.pump();
    expect(find.text('Use só números, por exemplo 5,3.'), findsNothing);
    await tester.ensureVisible(find.text('Salvar atividade'));
    await tester.tap(find.text('Salvar atividade'));
    await tester.pump(const Duration(milliseconds: 300));
    final post = calls.singleWhere((c) => c.url.path == '/api/endurance/activities/recorded');
    expect(_body(post)['distanceMeters'], 5300);
    await tester.pump(const Duration(milliseconds: 300));
  });

  test('cor da linha no editor e métricas por modalidade', () {
    EnduranceWorkoutItem s(String kind, [EnduranceStepTarget? t]) => EnduranceWorkoutItem(kind: kind, target: t);
    expect(previewZone(s('active', const EnduranceStepTarget('pace', 'zone', 4, 4))), 4);
    expect(previewZone(s('rest')), 1);
    expect(previewZone(s('active')), 3); // 0,85
    expect(previewZone(s('warmup')), 1); // 0,65
    expect(previewZone(s('active', const EnduranceStepTarget('power', 'percentofthreshold', 100, 105))), 5);
    expect(enduranceMetrics('swim', 'zone').map((m) => m.$1), ['pace', 'css', 'heartrate']);
    expect(enduranceMetrics('ride', 'absolute').map((m) => m.$1), ['power', 'heartrate', 'speed', 'cadence', 'rpe']);
    expect(runZone(s('cooldown')), 2);
  });

  testWidgets('treino novo: rodagem padrão, prévia da API, repetição e salvar para o aluno', (tester) async {
    final calls = await _pump(tester, (r) => switch (r.url.path) {
          '/api/endurance/structure/preview' => _ok(_preview),
          '/api/endurance/scheduled' => _ok(_workout()),
          _ => _ok(null),
        }, EnduranceEditorPage(date: DateTime(2026, 12, 10), aluno: 'al1'));
    expect(find.text('Novo treino'), findsOneWidget);
    await _show(tester, find.text('Aquecimento'));
    expect(find.text('Aquecimento'), findsOneWidget);
    expect(find.text('Desaquecimento'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    final preview = calls.where((c) => c.url.path.endsWith('/structure/preview')).toList();
    expect(preview, hasLength(1));
    expect(_body(preview.single)['ownerId'], 'al1');
    expect(_body(preview.single)['date'], '2026-12-10');
    expect(find.text('52'), findsOneWidget); // carga arredondada

    await _show(tester, find.text('Repetição'));
    await tester.tap(find.text('Repetição'));
    await tester.pump();
    expect(find.text('4×'), findsOneWidget);

    await tester.tap(find.text('Salvar treino'));
    await tester.pump(const Duration(milliseconds: 300));
    final save = calls.lastWhere((c) => c.method == 'POST' && c.url.path == '/api/endurance/scheduled');
    final body = _body(save);
    expect(body['ownerId'], 'al1');
    expect(body['name'], 'Rodagem');
    final items = (body['structure'] as Map)['items'] as List;
    expect(items.map((i) => (i as Map)['type']), ['step', 'step', 'repeat', 'step']); // antes do desaquecimento
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('rota /endurance/calendario?aluno=al1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editar passo na gaveta: duração por distância vai no PUT', (tester) async {
    final calls = await _pump(tester, (r) => switch (r.url.path) {
          '/api/endurance/structure/preview' => _ok(_preview),
          _ => _ok(_workout()),
        }, const EnduranceEditorPage(id: 'w1'));
    expect(find.text('Editar treino'), findsOneWidget);
    await _show(tester, find.text('Aquecimento'));
    await tester.tap(find.text('Aquecimento'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Editar passo'), findsOneWidget);
    await tester.tap(find.text('Distância').last);
    await tester.pump();
    await Scrollable.ensureVisible(tester.element(find.text('Pronto')));
    await tester.pump();
    await tester.tap(find.text('Pronto'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Salvar treino'));
    await tester.pump(const Duration(milliseconds: 300));
    final put = calls.lastWhere((c) => c.method == 'PUT');
    expect(put.url.path, '/api/endurance/scheduled/w1');
    final body = _body(put);
    expect(body['expectedVersion'], 2);
    final first = ((body['structure'] as Map)['items'] as List).first as Map;
    expect(first['duration'], {'type': 'distance', 'value': 1000.0});
    expect(tester.takeException(), isNull);
  });

  testWidgets('treino já feito não abre a execução', (tester) async {
    await _pump(tester, (_) => _ok(_workout(status: 'completed')), const EnduranceRunPage(id: 'w1'));
    expect(find.text('Esse treino já foi feito.'), findsOneWidget);
  });

  testWidgets('execução: etapas pelo relógio, GPS, finalizar e gravar a atividade', (tester) async {
    var now = DateTime(2026, 12, 8, 7);
    var alerts = 0;
    var awake = false;
    final tracker = RunTracker(
      // onCancel no zone do teste: o cancel do Stream.empty() resolve no zone raiz e trava o fake async
      positions: () => StreamController<GpsFix>(onCancel: () async {}).stream,
      keepAwake: (on) async => awake = on,
      alert: () => alerts++,
      now: () => now,
    );
    final calls = await _pump(tester, (r) => switch (r.url.path) {
          '/api/endurance/activities/recorded' => _ok({'activityId': 'a1', 'duplicate': false}),
          _ => _ok(_workout()),
        }, EnduranceRunPage(id: 'w1', tracker: tracker, now: () => now));
    expect(find.text('Tiros curtos'), findsOneWidget);
    // aquecimento + 2× (tiro, recuperação) sem a última recuperação = 4 etapas
    expect(find.text('4'), findsOneWidget);
    await tester.tap(find.text('Começar'));
    await tester.pump();
    expect(awake, isTrue);
    expect(find.text('ETAPA 1 DE 4 · AQUECIMENTO'), findsOneWidget);

    Future<void> second({double? lat}) async {
      now = now.add(const Duration(seconds: 1));
      if (lat != null) tracker.onPosition((timestamp: now, lat: lat, lon: -46.6, alt: 760, accuracy: 5));
      await tester.pump(const Duration(seconds: 1));
    }

    await second(lat: -23.5500);
    await second(lat: -23.5501);
    await second(lat: -23.5502); // 3 s: o aquecimento acaba sozinho
    expect(alerts, 1);
    expect(find.text('ETAPA 2 DE 4 · TIRO'), findsOneWidget);
    expect(find.textContaining('GPS ±5 m'), findsOneWidget);

    await tester.tap(find.text('Próxima etapa'));
    await tester.pump();
    expect(find.text('ETAPA 3 DE 4 · RECUPERAÇÃO'), findsOneWidget);
    expect(alerts, 1); // pular na mão não toca o alerta

    await second(lat: -23.5503);
    await tester.tap(find.text('Finalizar'));
    await tester.pump();
    await tester.tap(find.text('Toque de novo para finalizar'));
    await tester.pump();
    expect(find.text('Esforço percebido'), findsOneWidget);
    expect(awake, isFalse);
    await tester.tap(find.text('7'));
    await tester.pump();
    await tester.tap(find.text('Salvar atividade'));
    await tester.pump(const Duration(milliseconds: 300));

    final post = calls.singleWhere((c) => c.url.path == '/api/endurance/activities/recorded');
    final body = _body(post);
    expect(body['scheduledWorkoutId'], 'w1');
    expect(body['sport'], 'run');
    expect(body['rpe'], 7);
    expect(body['elapsedSeconds'], 4);
    expect(body['movingSeconds'], 4);
    expect(body['distanceMeters'], isNull); // com percurso, a API mede
    expect((body['points'] as List), hasLength(4));
    final laps = (body['laps'] as List).cast<Map>();
    expect(laps.map((l) => l['workoutStepIndex']), [0, 1, 2]);
    expect(laps.map((l) => l['isRest']), [false, false, true]);
    expect(body['startedAt'], '2026-12-08T${(DateTime(2026, 12, 8, 7).toUtc().hour).toString().padLeft(2, '0')}:00:00.000Z');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('rota /endurance/atividades/a1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
