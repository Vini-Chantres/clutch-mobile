import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/assessment/presencial_session.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/assessment/presencial/apresentacao_page.dart';
import 'package:clutch/pages/assessment/presencial/presencial_flow_page.dart';
import 'package:clutch/pages/assessment/presencial/presencial_parts.dart';
import 'package:clutch/pages/assessment/presencial/sec_cardio.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _avaliacao(String id,
        {String status = 'rascunho', String? assessedAt, Map<String, Object?>? presencial, Map<String, Object?>? composition}) =>
    {
      'id': id, 'version': 2, 'ownerId': 's1', 'createdById': '1', 'createdByName': 'Maria Lima',
      'createdByRole': 'personal', 'assessedAt': assessedAt ?? '2026-12-01T12:00:00Z', 'fotos': const [],
      'canEdit': true, 'origem': 'presencial', 'status': status, 'draftData': null,
      'presencial': presencial, 'composition': composition,
    };

const _avaliado = {'nome': 'Ana Souza', 'sexo': 'F', 'idade': 30, 'altura': 165};

void main() {
  test('pace e duração no formato do APP', () {
    expect(paceText(275), '4:35');
    expect(durationText(725), '12:05');
    expect(durationText(3725), '1:02:05');
  });

  group('presencial em 390 px', () {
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
        ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Maria', role: 'personal'));
      final auth = AuthState(store);
      await auth.initialize();
      final api = ApiClient(
          baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
          billing: BillingGate(), client: mock);
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api)],
        child: MaterialApp.router(
          theme: buildTheme(Brightness.dark),
          routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: page))]),
        ),
      ));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return calls;
    }

    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});
    http.Response fail(int code, String error) => http.Response.bytes(
        utf8.encode(jsonEncode({'error': error})), code, headers: {'content-type': 'application/json'});

    Future<void> settle(WidgetTester tester, [int ms = 300]) async {
      for (var i = 0; i < ms ~/ 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('nova presencial: monta, anda pelas seções, digita no teclado e salva o rascunho', (tester) async {
      final calls = await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('POST', '/api/avaliacoes/presencial') => ok(_avaliacao('a1')),
          ('GET', '/api/avaliacoes') => ok(const []),
          ('GET', '/api/professional-preferences') => ok(const <String, Object?>{}),
          ('POST', '/api/avaliacoes/presencial/calcular') => ok({'avaliado': _avaliado}),
          ('PUT', '/api/avaliacoes/a1/rascunho') => ok(_avaliacao('a1')),
          _ => fail(404, 'Não encontrado.'),
        },
        const PresencialFlowPage(studentId: 's1'),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Montar avaliação'), findsWidgets);
      expect(find.textContaining('Ana · salvo'), findsOneWidget);

      // Montar → Saúde pelo botão principal.
      await tester.tap(find.text('Próxima: Saúde e histórico'));
      await settle(tester);
      expect(find.text('Saúde e histórico'), findsWidgets);
      expect(tester.takeException(), isNull);

      // "Ir para" abre a lista; pula para Composição.
      await tester.tap(find.text('Ir para ▾'));
      await settle(tester);
      await tester.tap(find.text('Composição corporal').last);
      await settle(tester);
      expect(find.text('Composição corporal'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Toca no peso e digita 72,5 no teclado próprio.
      final peso = find.byWidgetPredicate((w) => w is NumField && w.field == 'peso');
      await tester.ensureVisible(peso);
      await tester.tap(peso);
      await settle(tester);
      expect(find.text('OK ›'), findsOneWidget);
      for (final k in ['7', '2', ',', '5']) {
        await tester.tap(find.text(k).last);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(find.text('OK ›'));
      await settle(tester, 900);
      final saves = calls.where((c) => c.method == 'PUT' && c.url.path == '/api/avaliacoes/a1/rascunho').toList();
      expect(saves, isNotEmpty);
      final draft = PresencialDraft.tryParse((jsonDecode(saves.last.body) as Map)['draftData'] as String)!;
      expect(draft.num['peso'], 72.5);
      expect(draft.step, 'comp');
      expect(tester.takeException(), isNull);

      // Avança até o Resultado: o botão final envia para o aluno.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await settle(tester);
      await tester.tap(find.text('Ir para ▾'));
      await settle(tester);
      await tester.tap(find.text('Resultado').last);
      await settle(tester);
      expect(find.text('Salvar e enviar para Ana'), findsOneWidget);
      expect(find.text('Apresentar agora'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ver: abre no resultado, só leitura, com Apresentação e Editar', (tester) async {
      final calls = await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/avaliacoes/v1') => ok(_avaliacao('v1',
              status: 'finalizada',
              presencial: {'secoes': ['comp'], 'metas': ['Dormir 7 h'], 'recado': 'Boa!'},
              composition: {'weight': 70.0, 'bodyFatPercent': 24.0})),
          ('GET', '/api/avaliacoes') => ok(const []),
          ('GET', '/api/professional-preferences') => ok(const <String, Object?>{}),
          ('POST', '/api/avaliacoes/presencial/calcular') => ok({'avaliado': _avaliado}),
          _ => fail(404, 'Não encontrado.'),
        },
        const PresencialFlowPage(studentId: 's1', ver: 'v1'),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Resultado'), findsWidgets);
      expect(find.textContaining('só leitura'), findsOneWidget);
      expect(find.text('Apresentação'), findsOneWidget);
      expect(find.text('Editar'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('Criada por Maria Lima'), 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('Criada por Maria Lima'), findsOneWidget);
      expect(calls.where((c) => c.url.path.endsWith('/rascunho')), isEmpty);

      await tester.tap(find.text('Editar'));
      await settle(tester);
      expect(find.textContaining('editando'), findsOneWidget);
      expect(find.text('Composição corporal'), findsWidgets);
    });

    testWidgets('ver: "Abrir" do Revisar seções navega mesmo só leitura (APP 5f872e0)', (tester) async {
      await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/avaliacoes/v1') => ok(_avaliacao('v1',
              status: 'finalizada',
              presencial: {'secoes': ['comp'], 'metas': ['Dormir 7 h']},
              composition: {'weight': 70.0, 'bodyFatPercent': 24.0})),
          ('GET', '/api/avaliacoes') => ok(const []),
          ('GET', '/api/professional-preferences') => ok(const <String, Object?>{}),
          ('POST', '/api/avaliacoes/presencial/calcular') => ok({'avaliado': _avaliado}),
          _ => fail(404, 'Não encontrado.'),
        },
        const PresencialFlowPage(studentId: 's1', ver: 'v1'),
      );
      final abrir = find.text('Abrir');
      await tester.scrollUntilVisible(abrir, 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(abrir);
      await settle(tester);
      expect(find.text('Resultado'), findsNothing);
      expect(find.textContaining('só leitura'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('apresentação: capa com antes × depois e troca de slide', (tester) async {
      await pump(
        tester,
        (r) => switch ((r.method, r.url.path)) {
          ('GET', '/api/avaliacoes/p2') => ok(_avaliacao('p2',
              status: 'finalizada',
              assessedAt: '2026-12-01T12:00:00Z',
              presencial: {'secoes': ['comp'], 'zonaGordura': 'Fitness', 'sexo': 'F'},
              composition: {'weight': 68.0, 'bodyFatPercent': 22.0, 'leanMass': 53.0, 'fatMass': 15.0})),
          ('GET', '/api/avaliacoes/p1') => ok(_avaliacao('p1',
              status: 'finalizada',
              assessedAt: '2026-10-01T12:00:00Z',
              presencial: {'secoes': ['comp']},
              composition: {'weight': 70.0, 'bodyFatPercent': 25.0, 'leanMass': 52.5, 'fatMass': 17.5})),
          ('GET', '/api/avaliacoes') => ok([
              {'id': 'p2', 'version': 1, 'assessedAt': '2026-12-01T12:00:00Z', 'origem': 'presencial'},
              {'id': 'p1', 'version': 1, 'assessedAt': '2026-10-01T12:00:00Z', 'origem': 'presencial'},
            ]),
          ('GET', '/api/trainer/students') => ok([
              {'studentId': 's1', 'name': 'Ana Souza', 'weeks': const []},
            ]),
          _ => fail(404, 'Não encontrado.'),
        },
        const ApresentacaoPage(id: 'p2', studentId: 's1'),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('ANTES × DEPOIS'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('% gordura'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Próximo slide'));
      await settle(tester, 500);
      expect(find.text('Composição'), findsOneWidget);
      expect(find.textContaining('22,0%'), findsWidgets);
      expect(find.textContaining(' · Fitness · antes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
