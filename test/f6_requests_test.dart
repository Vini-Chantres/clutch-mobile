import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/requests_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/layout/pending_counts.dart';
import 'package:clutch/pages/requests/requests_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _msg(String body, {bool mine = false, String at = '2026-12-01T10:00:00Z'}) => {
      'id': 'm-$body', 'authorUserId': mine ? '1' : 'p', 'authorName': mine ? 'Maria' : 'Rafa',
      'authorRole': mine ? 'student' : 'personal', 'mine': mine, 'body': body, 'createdAt': at,
    };

Map<String, Object?> _req(String id,
        {String status = 'open', int reason = 1, bool awaiting = false, String at = '2026-12-01T10:00:00Z',
        List<Map<String, Object?>>? messages}) =>
    {
      'id': id, 'studentId': '1', 'studentName': 'Maria', 'trainerId': 'p', 'trainerName': 'Rafa',
      'nutritionistId': null, 'nutritionistName': null, 'gymId': null, 'gymName': null, 'status': status,
      'awaitingMyAction': awaiting, 'canReply': status == 'open', 'createdAt': at, 'finishedAt': null,
      'finishedByUserId': null, 'finishedByName': status == 'finished' ? 'Rafa' : null,
      'messages': messages ?? [_msg('Posso trocar o treino de execução?', mine: true)], 'reason': reason,
      'subjectId': null, 'subjectLabel': null,
    };

StudentRequest _parse(Map<String, Object?> j) =>
    StudentRequest.fromJson(jsonDecode(jsonEncode(j)) as Map<String, dynamic>);

void main() {
  group('filtro das solicitações', () {
    final all = [
      _parse(_req('a', reason: 1, at: '2026-12-01T10:00:00Z')),
      _parse(_req('b', status: 'finished', reason: 2, at: '2026-12-05T10:00:00Z',
          messages: [_msg('Dieta'), _msg('Resposta com EXECUÇÃO')])),
    ];

    test('situação, motivo, datas inclusivas e busca sem acento na conversa toda', () {
      expect(filterRequests(all, situacao: 'open').map((r) => r.id), ['a']);
      expect(filterRequests(all, motivo: RequestReason.diet).map((r) => r.id), ['b']);
      final d1 = all[0].createdAt;
      expect(filterRequests(all, ate: DateTime(d1.year, d1.month, d1.day)).map((r) => r.id), ['a']);
      expect(filterRequests(all, de: all[1].createdAt).map((r) => r.id), ['b']);
      expect(filterRequests(all, busca: 'execucao').map((r) => r.id), ['a', 'b']);
      expect(filterRequests(all, busca: 'nada'), isEmpty);
    });

    test('motivo lê o número da API e manda o número de volta', () {
      expect(RequestReason.parse(4), RequestReason.assessment);
      expect(RequestReason.parse('Diet'), RequestReason.diet);
      expect(RequestReason.parse(99), RequestReason.other);
      expect(RequestReason.all.last.$2, 'Outro motivo');
    });
  });

  group('tela em 390 px', () {
    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

    Future<(List<http.Request>, PendingCounts)> pump(WidgetTester tester, http.Response Function(http.Request) handler,
        {String role = 'student'}) async {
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
        ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Maria', role: role));
      final auth = AuthState(store);
      await auth.initialize();
      final api = ApiClient(
          baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
          billing: BillingGate(), client: mock);
      final counts = PendingCounts();
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          Provider.value(value: api),
          ChangeNotifierProvider.value(value: counts),
        ],
        child: MaterialApp.router(
          theme: buildTheme(Brightness.dark),
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, _) => const Scaffold(body: RequestsPage())),
          ]),
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return (calls, counts);
    }

    testWidgets('aluno abre uma solicitação para o único personal', (tester) async {
      var list = <Object?>[];
      final (calls, counts) = await pump(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/solicitacoes') {
          list = [_req('n', awaiting: true)];
          return ok(_req('n'));
        }
        return switch ((r.method, r.url.path)) {
          ('GET', '/api/trainer-student-links') => ok([
              {'id': 'l1', 'status': 'accepted', 'studentId': '1', 'trainerId': 'p', 'trainerName': 'Rafa'},
            ]),
          ('GET', '/api/nutritionist-patient-links') => ok(const []),
          ('GET', '/api/solicitacoes') => ok(list),
          _ => http.Response('', 404),
        };
      });
      expect(find.text('Nova solicitação'), findsOneWidget);
      expect(find.textContaining('Para Rafa', findRichText: true), findsOneWidget);
      expect(find.text('Você ainda não abriu nenhuma solicitação.'), findsOneWidget);

      await tester.tap(find.text('Selecione o motivo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dieta').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Troca de refeição');
      await tester.tap(find.text('Enviar'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final post = calls.singleWhere((r) => r.method == 'POST');
      expect(jsonDecode(post.body), {'message': 'Troca de refeição', 'recipientUserId': 'p', 'reason': 2});
      expect(find.text('Solicitação enviada.'), findsOneWidget);
      expect(counts.requests, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('personal responde e finaliza; filtro que não acha nada avisa', (tester) async {
      final (calls, _) = await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/solicitacoes') => ok([_req('a', awaiting: true)]),
          ('POST', '/api/solicitacoes/a/responder') => ok(_req('a')),
          ('POST', '/api/solicitacoes/a/finalizar') => ok(_req('a', status: 'finished')),
          _ => http.Response('', 404),
        },
        role: 'personal',
      );
      expect(find.text('Pedidos dos alunos'), findsOneWidget);
      expect(find.text('Nova solicitação'), findsNothing);
      expect(find.text('Maria'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Escrever...'), 'Pode sim');
      await tester.tap(find.text('Enviar'));
      await tester.pump(const Duration(milliseconds: 300));
      final reply = calls.singleWhere((r) => r.url.path.endsWith('/responder'));
      expect(jsonDecode(reply.body), {'message': 'Pode sim'});

      await tester.tap(find.text('Finalizar'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls.where((r) => r.url.path.endsWith('/finalizar')), hasLength(1));
      expect(find.text('Solicitação finalizada.'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Buscar na conversa...'), 'zzz');
      await tester.pump();
      expect(find.text('Nenhuma solicitação com esses filtros.'), findsOneWidget);
      await tester.tap(find.text('Limpar'));
      await tester.pump();
      expect(find.text('Nenhuma solicitação com esses filtros.'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
