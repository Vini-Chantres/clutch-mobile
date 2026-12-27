import 'dart:async';
import 'dart:convert';

import 'package:clutch/api/api_client.dart';
import 'package:clutch/auth/auth_api.dart';
import 'package:clutch/auth/auth_state.dart';
import 'package:clutch/auth/session_store.dart';
import 'package:clutch/api/billing_api.dart';
import 'package:clutch/billing/billing_models.dart';
import 'package:clutch/billing/store.dart';
import 'package:clutch/pages/billing/checkout_return_page.dart';
import 'package:clutch/pages/billing/my_subscription_page.dart';
import 'package:clutch/pages/billing/plans_page.dart';
import 'package:clutch/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _plan(String code, String name, int monthly, {bool free = false, int trial = 0, int? clients}) => {
      'code': code, 'name': name, 'description': 'Plano $name', 'isFree': free, 'maxClients': clients,
      'maxWorkoutRoutines': null, 'maxDiets': null, 'includesAiWorkout': !free, 'includesAiDiet': false,
      'trialDays': trial,
      'prices': [
        {'cycle': 'monthly', 'storeProductId': free ? null : 'clutch.$code.monthly', 'months': 1, 'discountPercent': 0, 'totalPriceCents': monthly},
        {'cycle': 'annual', 'storeProductId': free ? null : 'clutch.$code.annual', 'months': 12, 'discountPercent': 20, 'totalPriceCents': monthly * 12 * 8 ~/ 10},
      ],
    };

Map<String, Object?> _sub(String id, {String status = 'active', String method = 'card', int amount = 4990, String plan = 'pro'}) => {
      'id': id, 'planCode': plan, 'planName': plan == 'pro' ? 'Pro' : 'Max', 'cycle': 'monthly', 'method': method,
      'status': status, 'amountCents': amount, 'paidThrough': '2027-01-10T12:00:00Z',
      'trialEndsAt': status == 'trialing' ? '2026-12-20T12:00:00Z' : null, 'canceledAt': null,
    };

Map<String, Object?> _status({Object? sub, Object? pending, bool access = true, bool trial = true, String? plan, List<String> stores = const ['googleplay']}) => {
      'planCode': plan ?? (sub as Map?)?['planCode'], 'planName': null, 'hasAccess': access, 'trialAvailable': trial,
      'subscription': sub, 'pending': pending, 'lifetime': false, 'grantEndsAt': null, 'stores': stores,
    };

/// Loja de mentira: vende o "pro" mensal com teste e o "max", e deixa o teste mandar os eventos.
class _FakeStore implements Store {
  final events = StreamController<List<PurchaseDetails>>.broadcast();
  final bought = <(String, String, bool)>[];
  final finished = <PurchaseDetails>[];

  @override
  String get id => 'googleplay';
  @override
  Stream<List<PurchaseDetails>> get purchases => events.stream;
  @override
  Future<Map<String, StoreOffer>> offers(Set<String> productIds, {required bool trial}) async => {
        if (productIds.contains('clutch.pro.monthly'))
          'clutch.pro.monthly': StoreOffer('clutch.pro.monthly', 5490, trial: trial),
        if (productIds.contains('clutch.max.monthly')) 'clutch.max.monthly': const StoreOffer('clutch.max.monthly', 9990),
      };
  @override
  Future<void> buy(StoreOffer offer, {required String userId, required bool upgrade}) async =>
      bought.add((offer.productId, userId, upgrade));
  @override
  Future<void> restore() async {}
  @override
  Future<void> finish(PurchaseDetails purchase) async => finished.add(purchase);
}

PurchaseDetails _purchase(PurchaseStatus status) => PurchaseDetails(
      productID: 'clutch.pro.monthly',
      verificationData: PurchaseVerificationData(
          localVerificationData: '', serverVerificationData: 'token-1', source: 'google_play'),
      transactionDate: null,
      status: status,
    )..pendingCompletePurchase = status == PurchaseStatus.purchased;

void main() {
  group('BillingText e checkout', () {
    test('valor no N2 do pt-BR, sem o R\$', () {
      expect(BillingText.amount(123456), '1.234,56');
      expect(BillingText.amount(4990), '49,90');
      expect(BillingText.amount(0), '0,00');
    });

    test('o que o plano inclui', () {
      final unlimited = BillingPlan.fromJson({'code': 'x', 'name': 'X', 'prices': []});
      expect(BillingText.features(unlimited), [
        'Alunos e pacientes ilimitados',
        'Temporada: periodização com fases, carga e marcos',
        'Endurance: corrida, bike e natação',
      ]);
      final p = BillingPlan.fromJson(jsonDecode(jsonEncode(_plan('pro', 'Pro', 4990, clients: 30))) as Map<String, dynamic>);
      expect(BillingText.features(p), [
        'Até 30 alunos ou pacientes',
        'Temporada: periodização com fases, carga e marcos',
        'Endurance: corrida, bike e natação',
        'Treinos criados com IA',
      ]);
      final base = BillingPlan.fromJson({'code': 'b', 'name': 'Base', 'isFree': true, 'maxClients': 1, 'prices': []});
      expect(BillingText.features(base), ['1 aluno ou paciente']);
    });

  });

  test('preço da loja diferente do site tira o preço riscado', () {
    const plan = BillingPlan(code: 'c', name: 'Completo', prices: [
      BillingPlanPrice('monthly', 1, 0, 5990, storeProductId: 'clutch.c.monthly', compareAtCents: 7980),
    ]);
    expect(plan.withPrice('monthly', 5990).prices.single.compareAtCents, 7980);
    final other = plan.withPrice('monthly', 6490).prices.single;
    expect((other.totalPriceCents, other.compareAtCents, other.storeProductId), (6490, null, 'clutch.c.monthly'));
  });

  group('telas em 390 px', () {
    http.Response ok(Object? data) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': data})), 200, headers: {'content-type': 'application/json'});

    Future<List<http.Request>> pump(WidgetTester tester, Widget page, http.Response Function(http.Request) handler,
        {String role = 'personal', Store? shop}) async {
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
        ..stored = StoredSession('A', 'R', AuthUser(id: '1', email: 'a@a', username: 'Ana', role: role));
      final auth = AuthState(store);
      await auth.initialize();
      final api = ApiClient(
          baseUrl: base, auth: auth, authApi: AuthApi(base, mock), language: ExerciseLanguage(prefs),
          billing: BillingGate(), client: mock);
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: auth), Provider.value(value: api),
          ChangeNotifierProvider(lazy: false, create: (_) => StorePurchases(BillingApi(api), shop)),
        ],
        child: MaterialApp.router(
          theme: buildTheme(Brightness.dark),
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, _) => Scaffold(body: page)),
            GoRoute(path: '/assinatura', builder: (_, _) => const Scaffold(body: Text('ROTA assinatura'))),
            GoRoute(path: '/assinatura/retorno', builder: (_, _) => const Scaffold(body: Text('ROTA retorno'))),
          ]),
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return calls;
    }

    final plans = [_plan('free', 'Grátis', 0, free: true), _plan('pro', 'Pro', 4990, trial: 7), _plan('max', 'Max', 9990)];

    Future<void> tapVisible(WidgetTester tester, String text) async {
      final target = find.text(text).first;
      await tester.scrollUntilVisible(target, 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    testWidgets('compra na loja: a API confirma, a compra é finalizada e abre a assinatura', (tester) async {
      final store = _FakeStore();
      final calls = await pump(
        tester,
        const PlansPage(),
        (r) => switch (r.url.path) {
          '/api/billing/plans' => ok(plans),
          '/api/billing/subscription' => ok(_status(access: false, plan: null)),
          '/api/billing/store/purchases' => ok(_status(sub: _sub('s1', method: 'googleplay', status: 'trialing'))),
          _ => http.Response('', 404),
        },
        shop: store,
      );
      // Preço da loja, não o do site.
      expect(find.textContaining('54,90', findRichText: true), findsWidgets);
      await tapVisible(tester, 'Começar teste grátis');
      expect(store.bought, [('clutch.pro.monthly', '1', false)]);

      store.events.add([_purchase(PurchaseStatus.purchased)]);
      await tester.pumpAndSettle();
      final post = calls.singleWhere((r) => r.url.path == '/api/billing/store/purchases');
      expect(jsonDecode(post.body), {'store': 'googleplay', 'purchaseId': 'token-1'});
      expect(store.finished, hasLength(1));
      expect(find.text('ROTA assinatura'), findsOneWidget);
    });

    testWidgets('com alunos demais para o Base, encerrar um devolve o acesso', (tester) async {
      var ended = false;
      Map<String, Object?> link(String id, String name) =>
          {'id': id, 'status': 'accepted', 'trainerId': '1', 'studentId': 's$id', 'studentName': name};
      final calls = await pump(
        tester,
        const PlansPage(),
        (r) => switch (r.url.path) {
          '/api/billing/plans' => ok(plans),
          '/api/billing/subscription' => ok(ended
              ? {..._status(plan: 'free'), 'planName': 'Base'}
              : {..._status(access: false), 'clientsOverFreePlan': 2}),
          '/api/trainer-student-links' => ok([link('a', 'Bia'), if (!ended) link('b', 'Caio')]),
          '/api/trainer-student-links/b/end' => () {
              ended = true;
              return ok(link('b', 'Caio'));
            }(),
          _ => http.Response('', 404),
        },
      );
      expect(find.textContaining('mais do que o plano gratuito permite'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Caio'), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Encerrar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Encerrar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Encerrar').last); // confirma
      await tester.pumpAndSettle();
      expect(calls.where((r) => r.url.path.endsWith('/b/end')), hasLength(1));
      expect(find.text('Voltar ao plano gratuito'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('plano completo mostra o preço riscado e a economia só no mensal', (tester) async {
      final complete = {
        ..._plan('student-ai-complete', 'Completo', 5990),
        'prices': [
          {'cycle': 'monthly', 'months': 1, 'discountPercent': 0, 'totalPriceCents': 5990, 'compareAtCents': 7980},
          {'cycle': 'annual', 'months': 12, 'discountPercent': 40, 'totalPriceCents': 42990},
        ],
      };
      await pump(tester, const PlansPage(), (r) => switch (r.url.path) {
            '/api/billing/plans' => ok([complete]),
            '/api/billing/subscription' => ok(_status(plan: 'student-free', trial: false)),
            _ => http.Response('', 404),
          }, role: 'student');
      expect(find.textContaining('79,80'), findsOneWidget);
      expect(find.textContaining('19,90'), findsOneWidget);
      expect(find.text('Semestral'), findsNothing);
      await tester.tap(find.text('Anual'));
      await tester.pump();
      expect(find.textContaining('79,80'), findsNothing);
      expect(find.textContaining('35,83'), findsOneWidget);
    });

    testWidgets('API recusou: mostra o erro e não dá a compra por entregue', (tester) async {
      final store = _FakeStore();
      await pump(
        tester,
        const PlansPage(),
        (r) => switch (r.url.path) {
          '/api/billing/plans' => ok(plans),
          '/api/billing/subscription' => ok(_status(access: false, plan: null)),
          '/api/billing/store/purchases' => http.Response(jsonEncode({'error': 'Compra de outra conta.'}), 400),
          _ => http.Response('', 404),
        },
        shop: store,
      );
      store.events.add([_purchase(PurchaseStatus.purchased)]);
      await tester.pumpAndSettle();
      expect(find.text('Compra de outra conta.'), findsOneWidget);
      expect(store.finished, isEmpty);
      store.events.add([_purchase(PurchaseStatus.pending)]);
      await tester.pumpAndSettle();
      expect(find.textContaining('pagamento está pendente'), findsOneWidget);
    });

    testWidgets('assinatura da loja sobe de plano por ela; a do site não oferece compra', (tester) async {
      for (final (method, buttons) in [('googleplay', 1), ('card', 0), ('pix', 0)]) {
        final store = _FakeStore();
        await tester.pumpWidget(const SizedBox());
        await pump(
          tester,
          const PlansPage(),
          (r) => switch (r.url.path) {
            '/api/billing/plans' => ok(plans),
            '/api/billing/subscription' => ok(_status(sub: _sub('s1', method: method))),
            _ => http.Response('', 404),
          },
          shop: store,
        );
        await tester.scrollUntilVisible(find.text('Restaurar compras'), 200, scrollable: find.byType(Scrollable).first);
        expect(find.text('Subir para este plano', skipOffstage: false), findsNWidgets(buttons), reason: method);
        expect(find.text('Assinar', skipOffstage: false), findsNothing);
        if (buttons == 0) continue;
        await tester.scrollUntilVisible(find.text('Subir para este plano'), -200, scrollable: find.byType(Scrollable).first);
        await tapVisible(tester, 'Subir para este plano');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();
        expect(store.bought, [('clutch.max.monthly', '1', true)]);
      }
    });

    testWidgets('loja desligada na API: mostra os planos, sem vender', (tester) async {
      await pump(
        tester,
        const PlansPage(),
        (r) => switch (r.url.path) {
          '/api/billing/plans' => ok(plans),
          '/api/billing/subscription' => ok(_status(access: false, plan: null, stores: const [])),
          _ => http.Response('', 404),
        },
        shop: _FakeStore(),
      );
      expect(find.text('A compra pelo app não está disponível agora.'), findsOneWidget);
      expect(find.text('Assinar', skipOffstage: false), findsNothing);
      expect(find.text('Começar teste grátis', skipOffstage: false), findsNothing);
    });

    testWidgets('assinatura da loja é gerenciada nela', (tester) async {
      await pump(
        tester,
        const MySubscriptionPage(),
        (r) => r.url.path == '/api/billing/subscription'
            ? ok(_status(sub: _sub('s1', method: 'googleplay')))
            : http.Response('', 404),
      );
      expect(find.text('Gerenciar no Google Play'), findsOneWidget);
      expect(find.text('Cancelar assinatura'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('minha assinatura: cancelar mantém o acesso até o fim do período', (tester) async {
      final calls = await pump(
        tester,
        const MySubscriptionPage(),
        (r) => switch (r.url.path) {
          '/api/billing/subscription' => ok(_status(sub: _sub('s1'))),
          '/api/billing/subscription/cancel' => ok(_status(sub: _sub('s1', status: 'canceled'))),
          _ => http.Response('', 404),
        },
      );
      expect(find.text('Próxima cobrança'.toUpperCase()), findsOneWidget);
      await tester.tap(find.text('Cancelar assinatura'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(calls.where((r) => r.url.path.endsWith('/cancel')), hasLength(1));
      expect(find.text('Cancelada'), findsOneWidget);
      expect(find.textContaining('Assinatura cancelada. Seu acesso continua até'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aluno sem personal vê o Plano com IA e os planos embutidos', (tester) async {
      await pump(
        tester,
        const MySubscriptionPage(),
        (r) => switch (r.url.path) {
          '/api/billing/subscription' => ok(_status(sub: _sub('s1'))),
          '/api/billing/plans' => ok(plans),
          _ => http.Response('', 404),
        },
        role: 'student',
      );
      expect(find.text('Montar meu plano'), findsOneWidget);
      expect(find.text('Ver planos'), findsNothing);
      await tester.scrollUntilVisible(find.text('Plano atual'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Plano atual'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('retorno do checkout confere até o pagamento cair', (tester) async {
      var calls = 0;
      await pump(
        tester,
        const CheckoutReturnPage(interval: Duration(milliseconds: 10)),
        (r) {
          calls++;
          return ok(calls < 3
              ? _status(pending: _sub('s1', status: 'pending'))
              : _status(sub: _sub('s1', status: 'trialing')));
        },
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Teste grátis iniciado'), findsOneWidget);
      expect(find.text('R\$ 49,90'), findsNothing); // valor vai em trecho mono dentro da frase
      expect(find.textContaining('Nada foi cobrado agora.'), findsOneWidget);
    });
  });
}
