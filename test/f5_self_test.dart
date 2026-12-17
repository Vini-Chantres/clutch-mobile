import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/assessment/self_assessment.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/assessment/self/autoavaliacao_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/widgets/assessment/body_pain_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

SelfMeasure _m(String key) => SelfAssessmentCatalog.measures.firstWhere((m) => m.key == key);

Map<String, Object?> _avaliacao({String? draftData, Map<String, Object?>? composition, String status = 'rascunho'}) => {
      'id': 'av1', 'version': 2, 'ownerId': '1', 'createdById': '1', 'createdByName': 'Maria',
      'assessedAt': '2026-11-20T10:00:00Z', 'patologias': const [], 'medicamentos': const [], 'dores': const [],
      'vo2Stages': const [], 'fotos': const [], 'origem': 'autoavaliacao', 'status': status, 'draftData': draftData,
      'composition': composition, 'photoEstimateAvailable': false,
    };

void main() {
  group('mapa de dor e boneco da fita', () {
    test('região da dor: na frente o lado da imagem é o espelho', () {
      expect(BodyPainMap.regionFor('frente-deltoide-esquerdo'), (key: 'ombro_dir', label: 'Ombro Direito'));
      expect(BodyPainMap.regionFor('costas-deltoide-esquerdo'), (key: 'b_ombro_esq', label: 'Ombro Esquerdo (post.)'));
      expect(BodyPainMap.regionFor('frente-peitoral-direito')?.key, 'torax');
      expect(BodyPainMap.regionFor('frente-pelve')?.label, 'Pelve / Virilha');
      expect(BodyPainMap.regionFor('costas-eretor-esquerdo')?.key, 'b_lombar');
      expect(BodyPainMap.regionFor('nada'), isNull);
    });

    test('a medida acende só o lado dela', () {
      expect(selfMeasureLights('frente-abdominal-superior-esquerdo', _m('cintura')), isTrue);
      expect(selfMeasureLights('frente-biceps-esquerdo', _m('braco_d')), isTrue); // espelho
      expect(selfMeasureLights('frente-biceps-esquerdo', _m('braco_e')), isFalse);
      expect(selfMeasureLights('costas-biceps-femoral-esquerdo', _m('braco_e')), isFalse);
      expect(selfMeasureLights('costas-biceps-femoral-esquerdo', _m('coxa_e')), isTrue);
    });
  });

  group('autoavaliação em 390 px', () {
    Future<List<http.Request>> pump(WidgetTester tester, http.Response Function(http.Request) handler) async {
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
        ..stored = StoredSession('A', 'R', const AuthUser(id: '1', email: 'a@a', username: 'Maria Silva', role: 'student'));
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
            GoRoute(path: '/', builder: (_, _) => const Scaffold(body: AutoavaliacaoPage())),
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
    http.Response fail(int code, String error) => http.Response.bytes(
        utf8.encode(jsonEncode({'error': error})), code, headers: {'content-type': 'application/json'});
    final me = {'id': '1', 'email': 'a@a', 'username': 'Maria Silva', 'role': 'student', 'biologicalSex': 'female'};
    final links = [
      {'id': 'l1', 'status': 'accepted', 'trainerName': 'João Souza', 'studentId': '1', 'createdAt': '2026-10-01T10:00:00Z'},
    ];

    testWidgets('começa, salva o rascunho em PascalCase e mostra o mapa de dor', (tester) async {
      final calls = await pump(tester, (r) => switch ((r.method, r.url.path)) {
            ('GET', '/api/auth/me') => ok(me),
            ('GET', '/api/avaliacoes/latest') => ok(null),
            ('GET', '/api/trainer-student-links') => ok(links),
            ('GET', '/api/avaliacoes/autoavaliacao') => ok(null),
            ('POST', '/api/avaliacoes/autoavaliacao') => ok(_avaliacao()),
            ('PUT', '/api/avaliacoes/av1/rascunho') => ok(_avaliacao()),
            _ => fail(404, 'Não encontrado.'),
          });
      expect(find.text('Vamos medir seu ponto de partida, Maria'), findsOneWidget);
      expect(find.textContaining('João recebe tudo'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Começar'));
      await tester.pump(const Duration(milliseconds: 300));
      final put = calls.where((c) => c.method == 'PUT').single;
      final draft = jsonDecode(jsonDecode(put.body)['draftData'] as String) as Map<String, dynamic>;
      expect(draft['Step'], 1);
      expect(draft['Sex'], 'female');
      expect(find.text('Conte um pouco sobre você'), findsOneWidget);
      expect(find.byType(BodyPainMap), findsOneWidget);
      expect(find.text('Escolha um objetivo'), findsOneWidget);

      await tester.tap(find.text('Ganhar massa'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Continuar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('retoma o rascunho no passo 5 e finaliza', (tester) async {
      final d = SelfAssessmentDraft()
        ..step = 5
        ..goal = 'emag'
        ..sex = 'female'
        ..measures = {'cintura': 72}
        ..done = {'cintura'};
      final calls = await pump(tester, (r) => switch ((r.method, r.url.path)) {
            ('GET', '/api/auth/me') => ok(me),
            ('GET', '/api/avaliacoes/latest') => ok(null),
            ('GET', '/api/trainer-student-links') => ok(const []),
            ('GET', '/api/avaliacoes/autoavaliacao') => ok(_avaliacao(draftData: d.serialize())),
            ('PUT', '/api/avaliacoes/av1/rascunho') => ok(_avaliacao()),
            ('GET', '/api/avaliacoes/av1') => ok(_avaliacao()),
            ('PUT', '/api/avaliacoes/av1') => ok(_avaliacao(status: 'finalizada', composition: {
                'weight': 70, 'height': 170, 'waist': 72, 'bodyFatTapePercent': 24.3, 'leanMassTape': 53,
                'fatMassTape': 17, 'waistHeightRatio': 0.42, 'imc': 24.2,
              })),
            _ => fail(404, 'Não encontrado.'),
          });
      // O rascunho abre direto no passo onde parou, como no APP.
      expect(find.text('Como você está hoje?'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Ver meu resultado'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final update = calls.where((c) => c.method == 'PUT' && c.url.path == '/api/avaliacoes/av1').single;
      final body = jsonDecode(update.body) as Map<String, dynamic>;
      expect(body['finalize'], isTrue);
      expect(body['expectedVersion'], 2);
      expect(body['objetivo'], 'Perder gordura');
      expect((body['composition'] as Map)['waist'], 72);
      expect((body['composition'] as Map)['neck'], isNull); // só vale o que foi medido
      expect(find.text('Seu ponto de partida está salvo.'), findsOneWidget);
      expect(find.text('Gordura corporal'), findsOneWidget);
      expect(find.text('Concluir'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final step in [2, 3, 4]) {
      testWidgets('passo $step abre sem estourar em 390 px', (tester) async {
        final d = SelfAssessmentDraft()
          ..step = step
          ..goal = 'emag'
          ..measureKey = 'braco_d'
          ..scale = true;
        await pump(tester, (r) => switch ((r.method, r.url.path)) {
              ('GET', '/api/auth/me') => ok({...me, 'biologicalSex': null}),
              ('GET', '/api/avaliacoes/latest') => ok(_avaliacao(status: 'finalizada', composition: {'weight': 72, 'waist': 80})),
              ('GET', '/api/trainer-student-links') => ok(links),
              ('GET', '/api/avaliacoes/autoavaliacao') => ok(_avaliacao(draftData: d.serialize())),
              _ => fail(404, 'Não encontrado.'),
            });
        expect(find.text(['Suba na balança', 'Pegue a fita', '3 fotos de evolução'][step - 2]), findsOneWidget);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
