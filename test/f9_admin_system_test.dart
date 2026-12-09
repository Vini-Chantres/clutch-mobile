import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/api/news_api.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/pages/admin/system/device_inbox_page.dart';
import 'package:clutch/pages/admin/system/finance_commission_page.dart';
import 'package:clutch/pages/admin/system/news_sources_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('regras', () {
    test('formulário da fonte valida como o SourceForm', () {
      expect(validateNewsSource('', '').name, 'Informe o nome da fonte.');
      expect(validateNewsSource('', '').feedUrl, 'Informe o endereço do feed.');
      expect(validateNewsSource('x' * 121, 'https://a.com').name, 'Máximo de 120 caracteres.');
      expect(validateNewsSource('G1', 'g1.com/feed').feedUrl, 'Endereço inválido.');
      final ok = validateNewsSource('G1', 'HTTPS://g1.com/feed');
      expect((ok.name, ok.feedUrl), (null, null));
    });

    test('mensagem da leitura na hora', () {
      expect(ingestionMessage(const IngestionResult(3, 12, 0)), '12 notícia(s) nova(s) de 3 fonte(s).');
      expect(ingestionMessage(const IngestionResult(3, 2, 1, 5)),
          '2 nova(s) de 3 fonte(s). 1 com falha — veja a última leitura de cada fonte. 5 antiga(s) removida(s) por tempo.');
    });

    test('comissão: "0.##" pt-BR e arredondada para cima sobre R\$ 100', () {
      expect(formatCommissionPercent(10), '10');
      expect(formatCommissionPercent(7.5), '7,5');
      expect(formatCommissionPercent(2.99), '2,99');
      expect(commissionOn100(10), 1000);
      expect(commissionOn100(7.5), 750);
      expect(commissionOn100(2.999), 300);
    });

    test('reprocessar só falhou/ignorado/feito', () {
      expect(['failed', 'ignored', 'done', 'pending'].map(DeviceInboxAdminPage.canRetry), [true, true, true, false]);
    });
  });

  group('telas em 390 px', () {
    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

    Future<List<http.Request>> pump(WidgetTester tester, Widget page, http.Response Function(http.Request) handler) async {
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
        ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Ana', role: 'admin'));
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
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return calls;
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      await settle(tester);
    }

    Map<String, Object?> source(String id, String name, {String? error}) => {
          'id': id, 'name': name, 'feedUrl': 'https://$id.com/feed', 'active': true,
          'lastFetchedAt': '2026-12-08T10:00:00Z', 'lastError': error, 'articleCount': 4,
        };

    testWidgets('fontes: lista com erro da leitura, cria e lê na hora', (tester) async {
      var sources = [source('g1', 'G1', error: 'HTTP 404')];
      final calls = await pump(tester, const NewsSourcesPage(), (r) {
        if (r.url.path == '/api/admin/news/sources' && r.method == 'GET') return ok(sources);
        if (r.url.path == '/api/admin/news/sources' && r.method == 'POST') {
          sources = [...sources, source('uol', 'UOL')];
          return ok(sources.last);
        }
        if (r.url.path == '/api/admin/news/ingest') {
          return ok({'sourcesRead': 2, 'imported': 5, 'failed': 1, 'removed': 0});
        }
        return http.Response('', 404);
      });
      expect(find.text('G1'), findsOneWidget);
      expect(find.text('HTTP 404'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tap(tester, find.text('Nova fonte'));
      await tap(tester, find.text('Salvar'));
      expect(find.text('Informe o nome da fonte.'), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'UOL');
      await tester.enterText(fields.at(1), 'https://uol.com/feed');
      await tap(tester, find.text('Salvar'));
      final post = calls.firstWhere((r) => r.method == 'POST' && r.url.path.endsWith('/sources'));
      expect(jsonDecode(post.body), {'name': 'UOL', 'feedUrl': 'https://uol.com/feed', 'active': true});
      expect(find.text('UOL'), findsOneWidget);

      await tap(tester, find.text('Atualizar agora'));
      expect(find.textContaining('5 nova(s) de 2 fonte(s). 1 com falha'), findsOneWidget);
    });

    testWidgets('relógios: começa em "Falhou", reprocessa e troca o filtro', (tester) async {
      final calls = await pump(tester, const DeviceInboxAdminPage(), (r) {
        if (r.url.path == '/api/admin/endurance/inbox') {
          return ok({
            'items': [
              {
                'id': 'e1', 'provider': 'garmin', 'eventType': 'activities', 'status': 'failed', 'attempts': 5,
                'lastError': 'timeout', 'receivedAt': '2026-12-08T10:00:00Z', 'processedAt': null,
                'nextAttemptAt': '2026-12-08T11:00:00Z',
              },
            ],
            'total': 1,
          });
        }
        if (r.url.path.endsWith('/retry')) return http.Response('', 204);
        return http.Response('', 404);
      });
      expect(calls.first.url.query, 'page=1&status=failed');
      expect(find.text('garmin · activities'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tap(tester, find.text('Reprocessar'));
      expect(calls.any((r) => r.method == 'POST' && r.url.path == '/api/admin/endurance/inbox/e1/retry'), isTrue);

      await tap(tester, find.text('Todos'));
      expect(calls.last.url.query, 'page=1');
    });

    testWidgets('comissão: mostra o atual, valida e salva; mês atual não avança', (tester) async {
      final calls = await pump(
        tester,
        FinanceCommissionPage(now: () => DateTime(2026, 12, 9)),
        (r) => switch (r.url.path) {
          '/api/admin/financeiro/comissao' when r.method == 'GET' => ok({'percent': 10}),
          '/api/admin/financeiro/comissao' => ok({'percent': 7.5}),
          '/api/admin/financeiro/resumo' => ok({
              'commissionPercent': 10, 'from': '2026-12-01', 'to': '2026-12-09', 'paidCount': 3, 'paidCents': 30000,
              'commissionCents': 3000, 'professionalCents': 27000, 'reversedCount': 0, 'reversedCents': 0,
              'activeReceivers': 2, 'debtCents': 500,
              'professionals': [
                {'professionalId': 'p1', 'name': 'Bruno', 'paidCount': 3, 'paidCents': 30000, 'commissionCents': 3000, 'debtCents': 500},
              ],
              'payoutsToReview': [
                {'id': 'x', 'name': 'Bruno', 'amountCents': 10000, 'status': 2, 'createdAt': '2026-12-08T10:00:00Z'},
              ],
            }),
          _ => http.Response('', 404),
        },
      );
      expect(calls.firstWhere((r) => r.url.path.endsWith('/resumo')).url.query, 'de=2026-12-01&ate=2026-12-09');
      expect(find.textContaining('R\$ 90,00'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final field = find.byType(TextField);
      await tester.enterText(field, 'dez');
      await tap(tester, find.text('Salvar'));
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await settle(tester);
      expect(find.text('Informe a comissão em %, por exemplo 10 ou 7,5.'), findsOneWidget);

      await tester.enterText(field, '7,5');
      await tap(tester, find.text('Salvar'));
      final put = calls.firstWhere((r) => r.method == 'PUT');
      expect(jsonDecode(put.body), {'percent': 7.5});
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await settle(tester);
      expect(find.text('Comissão salva.'), findsOneWidget);

      final before = calls.length;
      await tap(tester, find.bySemanticsLabel('Próximo mês'));
      expect(calls.length, before);
      await tap(tester, find.bySemanticsLabel('Mês anterior'));
      expect(calls.last.url.query, 'de=2026-11-01&ate=2026-11-30');

      await tester.scrollUntilVisible(find.text('Por profissional'), 200);
      expect(find.text('Saques para conferir'), findsOneWidget);
      expect(find.text('Falhou'), findsOneWidget);
      expect(find.text('Bruno'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  });
}
