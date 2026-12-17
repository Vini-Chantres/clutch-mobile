import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/assessment/assessment_models.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/assessment/avaliacao_fisica_logic.dart';
import 'package:clutch/pages/assessment/avaliacao_fisica_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:clutch/widgets/assessment/assessment_comparison.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _assessment(String id, String date,
        {Map<String, Object?>? composition, bool canEdit = true, String origem = 'presencial', Object? presencial}) =>
    {
      'id': id, 'version': 4, 'ownerId': 's1', 'createdById': 'p1', 'createdByName': 'Rui',
      'createdByRole': 'personal', 'objetivo': 'Hipertrofia', 'assessedAt': date, 'patologias': ['Hipertensão'],
      'medicamentos': const [], 'dores': const [], 'vo2Stages': const [], 'fotos': const [],
      'composition': composition, 'readiness': null, 'physical': {'vo2Max': 40, 'squatKnee': true},
      'canEdit': canEdit, 'origem': origem, 'status': 'finalizada', 'comentarios': const [],
      'presencial': presencial,
    };

Map<String, Object?> _summary(String id, String date, {String origem = 'presencial'}) => {
      'id': id, 'version': 4, 'assessedAt': date, 'objetivo': 'Hipertrofia', 'createdByName': 'Rui',
      'createdByRole': 'personal', 'fotoCount': 2, 'canEdit': true, 'origem': origem,
    };

Avaliacao _a(Map<String, Object?> j) => Avaliacao.fromJson(jsonDecode(jsonEncode(j)) as Map<String, dynamic>);

void main() {
  group('regras da avaliação física', () {
    test('prévias do formulário', () {
      expect(previewImc(80, 180), 24.7);
      expect(previewImc(80, null), isNull);
      expect(previewRcq(80, 100), 0.8);
      expect(previewSkinfoldSum([1, 2, 3, 4, 5, 6, 7]), 28);
      expect(previewSkinfoldSum([1, 2, 3, 4, 5, 6, null]), isNull);
      expect(asymmetry(40, 36), 10);
      expect(asymmetry(0, 0), isNull);
      expect(vo2Estimate(6), 24.4);
      expect(nextStageSpeed(null, first: true), 5);
      expect(nextStageSpeed(7, first: false), 8);
    });

    test('comparação só com medida presente nas duas, e avisa método diferente', () {
      final a = _a(_assessment('a', '2026-01-10T12:00:00Z', composition: {'weight': 80, 'bodyFatPercent': 20}));
      final b = _a(_assessment('b', '2026-03-10T12:00:00Z', composition: {'weight': 78, 'bodyFatTapePercent': 22}));
      final rows = comparisonRows(a, b);
      expect(rows.map((r) => r.label), ['Peso', 'VO₂ máx']);
      expect(rows.first.delta, -2);
      expect(comparisonMethodNote(a, b), contains('só pela fita (22%)'));
      expect(comparisonMethodNote(a, a), isNull);
    });
  });

  group('tela da avaliação em 390 px', () {
    Future<List<http.Request>> pump(WidgetTester tester, http.Response Function(http.Request) handler,
        {String role = 'personal', Widget? page}) async {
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
        ..stored = StoredSession('A', 'R', AuthUser(id: 'me', email: 'a@a', username: 'Rui', role: role));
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
            GoRoute(
                path: '/',
                builder: (_, _) =>
                    Scaffold(body: page ?? const AvaliacaoFisicaPage(studentId: 's1', routePath: '/alunos/s1/avaliacao'))),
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

    http.Response api(http.Request r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/trainer-student-links') => ok([
              {'id': 'l1', 'status': 'accepted', 'trainerName': 'Rui', 'studentName': 'Ana', 'studentId': 's1',
                'awaitingMyResponse': false},
            ]),
          ('GET', '/api/avaliacoes/latest') =>
            ok(_assessment('a2', '2026-03-10T12:00:00Z', composition: {'weight': 78})),
          ('GET', '/api/avaliacoes') => ok([
              _summary('a2', '2026-03-10T12:00:00Z'),
              _summary('a1', '2026-01-10T12:00:00Z', origem: 'autoavaliacao'),
            ]),
          ('GET', '/api/avaliacoes/a1') => ok(_assessment('a1', '2026-01-10T12:00:00Z',
              composition: {'weight': 80}, origem: 'autoavaliacao', canEdit: false)),
          ('GET', '/api/avaliacoes/a2') =>
            ok(_assessment('a2', '2026-03-10T12:00:00Z', composition: {'weight': 78})),
          ('PUT', '/api/avaliacoes/a2') => ok(_assessment('a2', '2026-03-10T12:00:00Z')),
          _ => fail(404, 'Não encontrado.'),
        };

    testWidgets('personal vê decisões e histórico do aluno', (tester) async {
      await pump(tester, api);
      expect(find.text('Avaliação Física — Ana'), findsOneWidget);
      expect(find.text('Nova avaliação presencial'), findsOneWidget);
      expect(find.text('Fazer autoavaliação'), findsNothing);
      expect(find.text('Autoavaliação'), findsOneWidget);
      // Autoavaliação não tem apresentação; a presencial tem.
      expect(find.text('Apresentação'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ver abre o formulário travado com comentários; comparar mostra a tabela', (tester) async {
      await pump(tester, api);
      await tester.tap(find.text('Ver').last);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Comentários'), findsOneWidget);
      expect(find.text('Questionário de Saúde'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('← Voltar').first);
      await tester.pump();
      await tester.tap(find.text('Comparar'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Diferença'), findsOneWidget);
      expect(find.text('Peso'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('editar uma avaliação antiga salva com a versão esperada', (tester) async {
      final calls = await pump(tester, api);
      await tester.tap(find.text('Editar').first);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.scrollUntilVisible(find.text('Salvar alterações'), 400, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Salvar alterações'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final put = calls.singleWhere((r) => r.method == 'PUT');
      final body = jsonDecode(put.body) as Map<String, dynamic>;
      expect(body['expectedVersion'], 4);
      expect(body['patologias'], ['Hipertensão']);
      expect((body['composition'] as Map)['weight'], 78);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 20000));
      await tester.pump();
      expect(find.text('Avaliação atualizada.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aluno na própria avaliação: autoavaliação, sem presencial', (tester) async {
      await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/auth/me') => ok({'id': 'me', 'email': 'a@a', 'username': 'Bia', 'role': 'student'}),
          ('GET', '/api/avaliacoes/latest') => ok(null),
          ('GET', '/api/avaliacoes') => ok(const []),
          _ => fail(404, 'Não encontrado.'),
        },
        role: 'student',
        page: const AvaliacaoFisicaPage(),
      );
      expect(find.text('Avaliação Física — Bia'), findsOneWidget);
      expect(find.text('Fazer autoavaliação'), findsOneWidget);
      expect(find.text('Nova avaliação presencial'), findsNothing);
      expect(find.text('Nenhuma avaliação registrada ainda.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
